import Foundation

/// Sony's Remote Play sign-in, ported from Veyra's PsnService (src/ui/PsnService.cpp).
/// These are the public Remote Play client values from upstream, not a user credential.
enum PSNAuth {
    static let authorizeURL = URL(string: "https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/authorize")!
    static let tokenURL = URL(string: "https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/token")!
    static let redirectURL = "https://remoteplay.dl.playstation.net/remoteplay/redirect"
    static let redirectHost = "remoteplay.dl.playstation.net"
    static let redirectPath = "/remoteplay/redirect"
    static let clientID = "ba495a24-818c-472b-b12d-ff231c1b5745"
    static let clientSecret = "mvaiZkRsAsI1IBkY"
    static let scope = "psn:clientapp referenceDataService:countryConfig.read pushNotification:webSocket.desktop.connect sessionManager:remotePlaySession.system.update"
    static let loginLifetime: TimeInterval = 600

    static var basicAuthorization: String {
        "Basic " + Data("\(clientID):\(clientSecret)".utf8).base64EncodedString()
    }

    /// A token or code Sony sent: printable ASCII 33–126, at most 8192 bytes.
    static func validToken(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 8192 && value.utf8.allSatisfy { $0 >= 33 && $0 <= 126 }
    }

    static func randomHex(_ count: Int) -> String {
        let data = ChiakiLibrary.randomBytes(count: count) ?? {
            var g = SystemRandomNumberGenerator()
            return Data((0..<count).map { _ in UInt8.random(in: 0...255, using: &g) })
        }()
        return data.map { String(format: "%02x", $0) }.joined()
    }
}

/// One sign-in: the authorize URL to load and the state that the redirect must carry back.
struct PSNLoginAttempt: Sendable {
    let state: String
    let started: Date
    let authorizeURL: URL

    static func begin(now: Date = .now) -> PSNLoginAttempt {
        let state = PSNAuth.randomHex(32)
        var c = URLComponents(url: PSNAuth.authorizeURL, resolvingAgainstBaseURL: false)!
        c.queryItems = [
            .init(name: "service_entity", value: "urn:service-entity:psn"),
            .init(name: "response_type", value: "code"),
            .init(name: "client_id", value: PSNAuth.clientID),
            .init(name: "redirect_uri", value: PSNAuth.redirectURL),
            .init(name: "scope", value: PSNAuth.scope),
            .init(name: "request_locale", value: "en_US"),
            .init(name: "ui", value: "pr"),
            .init(name: "service_logo", value: "ps"),
            .init(name: "layout_type", value: "popup"),
            .init(name: "smcid", value: "remoteplay"),
            .init(name: "prompt", value: "always"),
            .init(name: "PlatformPrivacyWs1", value: "minimal"),
            .init(name: "duid", value: "0000000700410080" + PSNAuth.randomHex(16)),
            .init(name: "state", value: state),
        ]
        return PSNLoginAttempt(state: state, started: now, authorizeURL: c.url!)
    }

    /// The authorization code if `callback` is Sony's redirect for this attempt, else nil.
    func code(from callback: URL, now: Date = .now) -> String? {
        guard now.timeIntervalSince(started) <= PSNAuth.loginLifetime,
              now >= started,
              callback.absoluteString.utf8.count <= 16384,
              let c = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              c.scheme == "https", c.host == PSNAuth.redirectHost, c.path == PSNAuth.redirectPath,
              c.port == nil, c.user == nil, c.password == nil, c.fragment == nil,
              let items = c.queryItems else { return nil }
        let states = items.filter { $0.name == "state" }
        let codes = items.filter { $0.name == "code" }
        guard states.count == 1, states[0].value == state,
              codes.count == 1, let code = codes[0].value, PSNAuth.validToken(code),
              !items.contains(where: { $0.name == "error" }) else { return nil }
        return code
    }
}
