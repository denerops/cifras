import CryptoKit
import Foundation
import Security

public struct SpotifyPKCEChallenge: Equatable, Sendable {
    public let verifier: String
    public let challenge: String
    public let state: String

    public init(verifier: String, challenge: String, state: String) {
        self.verifier = verifier
        self.challenge = challenge
        self.state = state
    }
}

/// PKCE helpers + token exchange against accounts.spotify.com.
public struct SpotifyAuthSession: Sendable {
    private let clientID: String
    private let session: URLSession

    public init(clientID: String, session: URLSession = .shared) {
        self.clientID = clientID
        self.session = session
    }

    public static func makePKCE() -> SpotifyPKCEChallenge {
        let verifier = randomURLSafe(length: 64)
        let challenge = Self.codeChallenge(for: verifier)
        let state = randomURLSafe(length: 32)
        return SpotifyPKCEChallenge(verifier: verifier, challenge: challenge, state: state)
    }

    public static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public func authorizationURL(pkce: SpotifyPKCEChallenge) -> URL {
        var components = URLComponents(url: SpotifyConfig.authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: SpotifyConfig.redirectURI),
            URLQueryItem(name: "scope", value: SpotifyConfig.scopes),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "state", value: pkce.state),
        ]
        return components.url!
    }

    public static func parseCallback(_ url: URL) throws -> (code: String, state: String) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw SpotifyError.invalidCallback
        }
        let items = components.queryItems ?? []
        if let error = items.first(where: { $0.name == "error" })?.value {
            if error == "access_denied" { throw SpotifyError.authorizationDenied }
            throw SpotifyError.tokenExchangeFailed(error)
        }
        guard
            let code = items.first(where: { $0.name == "code" })?.value,
            let state = items.first(where: { $0.name == "state" })?.value,
            !code.isEmpty,
            !state.isEmpty
        else {
            throw SpotifyError.invalidCallback
        }
        return (code, state)
    }

    public func exchangeCode(_ code: String, verifier: String) async throws -> SpotifyTokenSet {
        var request = URLRequest(url: SpotifyConfig.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = [
            "client_id": clientID,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": SpotifyConfig.redirectURI,
            "code_verifier": verifier,
        ]
        request.httpBody = formEncode(body).data(using: .utf8)
        return try await decodeTokens(request: request)
    }

    public func refresh(using refreshToken: String) async throws -> SpotifyTokenSet {
        var request = URLRequest(url: SpotifyConfig.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = [
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
        ]
        request.httpBody = formEncode(body).data(using: .utf8)
        var tokens = try await decodeTokens(request: request)
        if tokens.refreshToken.isEmpty {
            tokens.refreshToken = refreshToken
        }
        return tokens
    }

    private func decodeTokens(request: URLRequest) async throws -> SpotifyTokenSet {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            let detail = String(data: data, encoding: .utf8) ?? "status \(status)"
            throw SpotifyError.tokenExchangeFailed(detail)
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        guard let access = json["access_token"] as? String else {
            throw SpotifyError.tokenExchangeFailed("access_token ausente")
        }
        let refresh = json["refresh_token"] as? String ?? ""
        let expiresIn = json["expires_in"] as? Int ?? 3600
        return SpotifyTokenSet(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: Date().addingTimeInterval(TimeInterval(expiresIn))
        )
    }

    private func formEncode(_ fields: [String: String]) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return fields
            .map { key, value in
                let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(k)=\(v)"
            }
            .joined(separator: "&")
    }

    private static func randomURLSafe(length: Int) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }
}
