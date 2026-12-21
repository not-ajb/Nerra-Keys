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

    func testBase64DecodeRejectsNonASCII() {
        XCTAssertNil(ChiakiLibrary.base64Decode("é"))
        XCTAssertNil(ChiakiLibrary.base64Decode("QUJD\u{80}"))
    }

    /// Referencing the PSN holepunch code forces its object, and with it curl, json-c,
    /// miniupnpc and libevent, into the link, so a missing dependency or framework fails here.
    func testRemoteDependenciesLink() {
        let fini: (ChiakiHolepunchSession?) -> Void = chiaki_holepunch_session_fini
        let discover: (ChiakiHolepunchSession?) -> ChiakiErrorCode = chiaki_holepunch_upnp_discover
        XCTAssertNotNil(fini as Any)
        XCTAssertNotNil(discover as Any)
    }

    func testRandomBytes() {
        let a = ChiakiLibrary.randomBytes(count: 32)
        let b = ChiakiLibrary.randomBytes(count: 32)
        XCTAssertEqual(a?.count, 32)
        XCTAssertNotEqual(a, b)
    }
}
