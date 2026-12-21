import XCTest
import ChiakiCore
@testable import NerraKeys

final class ChiakiLibraryTests: XCTestCase {
    func testInitializeSucceeds() { XCTAssertEqual(ChiakiLibrary.initialize(), CHIAKI_ERR_SUCCESS) }

    func testInitializeIsIdempotent() {
        _ = ChiakiLibrary.initialize()
        XCTAssertEqual(ChiakiLibrary.initialize(), CHIAKI_ERR_SUCCESS)
    }

    func testErrorDescription() { XCTAssertEqual(ChiakiLibrary.errorDescription(CHIAKI_ERR_SUCCESS), "Success") }

    func testBase64RoundTrip() {
        let d = Data([0x00, 0x01, 0xfe, 0xff, 0x41])
        XCTAssertEqual(ChiakiLibrary.base64Encode(d), "AAH+/0E=")
        XCTAssertEqual(ChiakiLibrary.base64Decode("AAH+/0E="), d)
    }

    func testBase64DecodeRejectsGarbage() { XCTAssertNil(ChiakiLibrary.base64Decode("@@@")) }

    func testRandomBytes() {
        let a = ChiakiLibrary.randomBytes(count: 32)
        let b = ChiakiLibrary.randomBytes(count: 32)
        XCTAssertEqual(a?.count, 32)
        XCTAssertNotEqual(a, b)
    }
}
