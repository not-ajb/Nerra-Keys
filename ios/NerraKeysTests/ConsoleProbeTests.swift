import XCTest
@testable import NerraKeys

final class ConsoleProbeTests: XCTestCase {
    func testUnreachableAddressIsNotFoundWithinTimeout() async {
        let start = ContinuousClock.now
        let status = await ConsoleProbe.status(of: ConsoleAddress("192.0.2.1")!, timeout: .seconds(2))
        XCTAssertEqual(status, .notFound)
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(4))
    }

    func testLoopbackWithNoConsoleIsNotFound() async {
        let status = await ConsoleProbe.status(of: ConsoleAddress("127.0.0.1")!, timeout: .seconds(1))
        XCTAssertEqual(status, .notFound)
    }

    func testRepeatedProbesReleaseSockets() async {
        for _ in 0..<20 { _ = await ConsoleProbe.status(of: ConsoleAddress("127.0.0.1")!, timeout: .milliseconds(200)) }
        let status = await ConsoleProbe.status(of: ConsoleAddress("127.0.0.1")!, timeout: .milliseconds(200))
        XCTAssertEqual(status, .notFound)
    }
}
