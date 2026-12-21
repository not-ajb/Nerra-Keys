import XCTest
@testable import NerraKeys

final class ConsoleRegistrationTests: XCTestCase {
    func testRegistrationWithNoConsoleFailsAndSavesNothing() async {
        let store = ConsoleStore(service: "io.github.notajb.nerrakeys.tests.\(UUID())")
        let start = ContinuousClock.now
        let result = await ConsoleRegistration.register(address: ConsoleAddress("127.0.0.1")!,
            accountID: PSNAccountID(decimal: "1")!, pin: PairingPIN("12345678")!)
        XCTAssertEqual(result, .failure(.failed))
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(6))
        XCTAssertEqual(store.load(), [])
    }

    func testWakeCredentialFromPaddedKey() {
        XCTAssertEqual(console(registKey: Data("1a2b3c4d".utf8) + Data(count: 8)).wakeCredential, 0x1a2b3c4d)
    }

    func testWakeCredentialFromFullKey() {
        XCTAssertEqual(console(registKey: Data("0123456789abcdef".utf8)).wakeCredential, 0x0123456789abcdef)
    }

    func testWakeCredentialRejectsNonHex() {
        XCTAssertNil(console(registKey: Data("zz".utf8) + Data(count: 14)).wakeCredential)
    }

    func testWakeWithoutCredentialIsFalse() async {
        let ok = await ConsoleProbe.wake(console(registKey: Data(count: 16)))
        XCTAssertFalse(ok)
    }
}
