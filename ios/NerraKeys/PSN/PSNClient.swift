import Foundation

enum PSNError: Error, Equatable {
    case rejected(status: Int)
    case badResponse
    case network
}

/// Turns a sign-in code into the PSN account ID. Tokens stay in this call and are dropped.
struct PSNClient: Sendable {
    private static let responseLimit = 256 * 1024
    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func accountID(forCode code: String) async throws -> PSNAccountID {
        let fields = [
            ("grant_type", "authorization_code"), ("code", code),
            ("scope", PSNAuth.scope), ("redirect_uri", PSNAuth.redirectURL),
        ]
        let form = fields.map { "\($0.0)=\(Self.encode($0.1))" }.joined(separator: "&")
        var tokenRequest = Self.request(PSNAuth.tokenURL)
        tokenRequest.httpMethod = "POST"
        tokenRequest.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        tokenRequest.httpBody = Data(form.utf8)
        let token = try await json(tokenRequest)
        guard let access = token["access_token"] as? String, PSNAuth.validToken(access) else {
            throw PSNError.badResponse
        }
        // Sony's token introspection puts the token in the path. Never log this URL.
        guard let infoURL = URL(string: PSNAuth.tokenURL.absoluteString + "/" + Self.encode(access)) else {
            throw PSNError.badResponse
        }
        let info = try await json(Self.request(infoURL))
        guard let userID = info["user_id"] as? String, let id = PSNAccountID(decimal: userID) else {
            throw PSNError.badResponse
        }
        return id
    }

    private static func encode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    private static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        r.httpShouldHandleCookies = false
        r.setValue(PSNAuth.basicAuthorization, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue("en-US", forHTTPHeaderField: "Accept-Language")
        return r
    }

    private func json(_ request: URLRequest) async throws -> [String: Any] {
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request, delegate: NoRedirects()) }
        catch { throw PSNError.network }
        guard let http = response as? HTTPURLResponse else { throw PSNError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw PSNError.rejected(status: http.statusCode) }
        guard data.count <= Self.responseLimit,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PSNError.badResponse
        }
        return object
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
