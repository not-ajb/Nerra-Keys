import XCTest
@testable import NerraKeys

final class PSNClientTests: XCTestCase {
    func testAccountIDFromCode() async throws {
        StubURLProtocol.responses = [
            "/2.0/oauth/token": (200, #"{"access_token":"tok123","refresh_token":"r","expires_in":3600}"#),
            "/2.0/oauth/token/tok123": (200, #"{"user_id":"1"}"#),
        ]
        let id = try await PSNClient(session: StubURLProtocol.session).accountID(forCode: "c")
        XCTAssertEqual(id.base64, "AQAAAAAAAAA=")
        let tokenRequest = StubURLProtocol.requests.first!
        XCTAssertEqual(tokenRequest.httpMethod, "POST")
        XCTAssertEqual(tokenRequest.value(forHTTPHeaderField: "Authorization"),
                       "Basic YmE0OTVhMjQtODE4Yy00NzJiLWIxMmQtZmYyMzFjMWI1NzQ1Om12YWlaa1JzQXNJMUlCa1k=")
        XCTAssertTrue(StubURLProtocol.bodies.first!.contains("grant_type=authorization_code"))
        XCTAssertTrue(StubURLProtocol.bodies.first!.contains("code=c"))
    }

    func testRejectedCodeThrows() async {
        StubURLProtocol.responses = ["/2.0/oauth/token": (400, #"{"error":"invalid_grant"}"#)]
        await XCTAssertThrowsErrorAsync(try await PSNClient(session: StubURLProtocol.session).accountID(forCode: "c")) {
            XCTAssertEqual($0 as? PSNError, .rejected(status: 400))
        }
    }

    func testMissingUserIDIsBadResponse() async {
        StubURLProtocol.responses = [
            "/2.0/oauth/token": (200, #"{"access_token":"tok123"}"#),
            "/2.0/oauth/token/tok123": (200, #"{"user_id":"not-a-number"}"#),
        ]
        await XCTAssertThrowsErrorAsync(try await PSNClient(session: StubURLProtocol.session).accountID(forCode: "c")) {
            XCTAssertEqual($0 as? PSNError, .badResponse)
        }
    }
}
