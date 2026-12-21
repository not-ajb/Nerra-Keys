import XCTest
@testable import NerraKeys

final class PSNAuthTests: XCTestCase {
    func testAuthorizeURLCarriesVeyraParameters() {
        let a = PSNLoginAttempt.begin()
        let items = URLComponents(url: a.authorizeURL, resolvingAgainstBaseURL: false)!.queryItems!
        let q = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value!) })
        XCTAssertEqual(q["client_id"], "ba495a24-818c-472b-b12d-ff231c1b5745")
        XCTAssertEqual(q["redirect_uri"], "https://remoteplay.dl.playstation.net/remoteplay/redirect")
        XCTAssertEqual(q["response_type"], "code")
        XCTAssertEqual(q["state"], a.state)
        XCTAssertEqual(a.state.count, 64)
        XCTAssertTrue(q["duid"]!.hasPrefix("0000000700410080"))
    }

    func testCallbackAcceptsMatchingState() {
        let a = PSNLoginAttempt.begin()
        let url = URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=v3.abc&state=\(a.state)")!
        XCTAssertEqual(a.code(from: url), "v3.abc")
    }

    func testCallbackRejectsForgedOrStale() {
        let a = PSNLoginAttempt.begin(now: Date(timeIntervalSince1970: 0))
        let soon = Date(timeIntervalSince1970: 1)
        let good = "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=x&state=\(a.state)"
        XCTAssertEqual(a.code(from: URL(string: good)!, now: soon), "x")
        XCTAssertNil(a.code(from: URL(string: good)!, now: Date(timeIntervalSince1970: 601)))
        XCTAssertNil(a.code(from: URL(string: good.replacingOccurrences(of: "remoteplay.dl", with: "evil"))!, now: soon))
        XCTAssertNil(a.code(from: URL(string: good + "&state=\(a.state)")!, now: soon))
        XCTAssertNil(a.code(from: URL(string: good + "&error=access_denied")!, now: soon))
        XCTAssertNil(a.code(from: URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=x&state=nope")!, now: soon))
    }
}
