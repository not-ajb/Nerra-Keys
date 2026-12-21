import XCTest
@testable import NerraKeys

final class ConsoleStoreTests: XCTestCase {
    private var store = ConsoleStore(service: "io.github.notajb.nerrakeys.tests.\(UUID())")
    private let sample = RegisteredConsole.sample

    override func tearDown() {
        try? store.remove(hostID: sample.hostID)
        super.tearDown()
    }

    func testSaveLoadRoundTrip() throws {
        try store.save(sample)
        XCTAssertEqual(store.load(), [sample])
    }

    func testSaveReplacesSameHostID() throws {
        try store.save(sample)
        var moved = sample
        moved.address = ConsoleAddress("192.168.1.99")!
        try store.save(moved)
        XCTAssertEqual(store.load(), [moved])
    }

    func testRemove() throws {
        try store.save(sample)
        try store.remove(hostID: sample.hostID)
        XCTAssertEqual(store.load(), [])
    }
}
