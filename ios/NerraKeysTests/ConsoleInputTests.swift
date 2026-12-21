import XCTest
@testable import NerraKeys

final class ConsoleInputTests: XCTestCase {
    func testAccountIDFromDecimalIsLittleEndian() {
        let id = PSNAccountID(decimal: "1")!
        XCTAssertEqual(id.bytes, [1, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(id.base64, "AQAAAAAAAAA=")
    }

    func testAccountIDBase64RoundTrip() {
        let id = PSNAccountID(decimal: "8467382910238471023")!
        XCTAssertEqual(PSNAccountID(base64: id.base64), id)
    }

    func testAccountIDRejectsBadInput() {
        XCTAssertNil(PSNAccountID(decimal: ""))
        XCTAssertNil(PSNAccountID(decimal: "18446744073709551616")) // UInt64.max + 1
        XCTAssertNil(PSNAccountID(decimal: "12a"))
        XCTAssertNil(PSNAccountID(base64: "AQAAAAAAAAA"))   // 11 chars
        XCTAssertNil(PSNAccountID(base64: "AQAAAAAAAAB="))  // non-canonical padding bits
    }

    func testConsoleAddressCanonicalizes() {
        XCTAssertEqual(ConsoleAddress(" 192.168.1.20 \n")?.ipv4, "192.168.1.20")
        XCTAssertEqual(ConsoleAddress("192.168.001.020")?.ipv4, "192.168.1.20")
    }

    func testConsoleAddressRejectsNonIPv4() {
        XCTAssertNil(ConsoleAddress("ps5.local"))
        XCTAssertNil(ConsoleAddress("fe80::1"))
        XCTAssertNil(ConsoleAddress("192.168.1"))
        XCTAssertNil(ConsoleAddress("256.1.1.1"))
        XCTAssertNil(ConsoleAddress(""))
    }

    func testPairingPINAcceptsGroupedDigits() {
        XCTAssertEqual(PairingPIN("1234 5678")?.value, 12345678)
        XCTAssertEqual(PairingPIN("00001234")?.value, 1234)
    }

    func testPairingPINRejectsWrongLength() {
        XCTAssertNil(PairingPIN("1234567"))
        XCTAssertNil(PairingPIN("123456789"))
        XCTAssertNil(PairingPIN("1234abcd"))
        XCTAssertNil(PairingPIN("１２３４５６７８")) // full-width digits
    }
}
