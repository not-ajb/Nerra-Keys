import XCTest
@testable import NerraKeys

final class Saved: @unchecked Sendable { var items: [RegisteredConsole] = [] }

extension ConsoleModel {
    static func stubbed(accountID: PSNAccountID? = nil,
                        probe: @escaping @Sendable (ConsoleAddress) async -> ConsoleStatus = { _ in .notFound },
                        register: @escaping @Sendable (ConsoleAddress, PSNAccountID, PairingPIN) async
                            -> Result<RegisteredConsole, RegistrationError> = { _, _, _ in .failure(.failed) },
                        save: @escaping @Sendable (RegisteredConsole) throws -> Void = { _ in }) -> ConsoleModel {
        let m = ConsoleModel(services: .init(probe: probe, register: register, wake: { _ in false },
                                             load: { [] }, save: save, remove: { _ in }))
        if let accountID { m.useAccount(accountID) }
        return m
    }
}

@MainActor
final class ConsoleModelTests: XCTestCase {
    func testBadAddressShowsMessageAndStaysOnStep() async {
        let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!)
        await m.submitAddress("ps5.local")
        XCTAssertEqual(m.step, .address)
        XCTAssertEqual(m.message, "Enter the console's IPv4 address, like 192.168.1.20.")
    }

    func testNotFoundAddressStaysOnStep() async {
        let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .notFound })
        await m.submitAddress("192.168.1.20")
        XCTAssertEqual(m.step, .address)
        XCTAssertTrue(m.message!.hasPrefix("Couldn't find a console at 192.168.1.20."))
    }

    func testFoundAddressMovesToPIN() async {
        let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .ready(name: "PS5", hostID: "abc") })
        await m.submitAddress("192.168.1.20")
        XCTAssertEqual(m.step, .pin)
    }

    func testSuccessfulPairingSavesAndFinishes() async {
        let saved = Saved()
        let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .ready(name: "PS5", hostID: "abc") },
                                     register: { _, _, _ in .success(.sample) }, save: { saved.items.append($0) })
        await m.submitAddress("192.168.1.20")
        await m.submitPIN("1234 5678")
        XCTAssertEqual(m.step, .done)
        XCTAssertEqual(saved.items, [.sample])
        XCTAssertEqual(m.consoles, [.sample])
    }

    func testFailedPairingSavesNothing() async {
        let saved = Saved()
        let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .ready(name: "PS5", hostID: "abc") },
                                     register: { _, _, _ in .failure(.failed) }, save: { saved.items.append($0) })
        await m.submitAddress("192.168.1.20")
        await m.submitPIN("12345678")
        XCTAssertEqual(m.step, .pin)
        XCTAssertEqual(saved.items, [])
        XCTAssertEqual(m.message, ConsoleModel.pairingFailedMessage)
    }
}
