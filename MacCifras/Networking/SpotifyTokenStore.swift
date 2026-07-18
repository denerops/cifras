import Foundation

public final class SpotifyTokenStore: @unchecked Sendable {
    public static let shared = SpotifyTokenStore()

    private let keychain: KeychainStore
    private let queue = DispatchQueue(label: "br.com.maccifras.spotify.tokens")
    private var cached: SpotifyTokenSet?

    private enum Keys {
        static let blob = "token_set"
        // Legacy split keys — migrated into `blob` on first read.
        static let access = "access_token"
        static let refresh = "refresh_token"
        static let expires = "expires_at"
    }

    public init(keychain: KeychainStore = KeychainStore()) {
        self.keychain = keychain
    }

    public func load() -> SpotifyTokenSet? {
        queue.sync {
            if let cached { return cached }
            let loaded = readFromKeychain()
            cached = loaded
            return loaded
        }
    }

    public func save(_ tokens: SpotifyTokenSet) throws {
        try queue.sync {
            try saveUnlocked(tokens)
        }
    }

    public func clear() {
        queue.sync {
            keychain.removeAll(keys: [Keys.blob, Keys.access, Keys.refresh, Keys.expires])
            cached = nil
        }
    }

    // MARK: - Private

    private func readFromKeychain() -> SpotifyTokenSet? {
        if let json = try? keychain.string(forKey: Keys.blob),
           let tokens = decodeBlob(json)
        {
            return tokens
        }
        // Drop pre-migration split items without reading them. Reading each one
        // from the login keychain would re-prompt for the macOS password.
        keychain.removeAll(keys: [Keys.access, Keys.refresh, Keys.expires])
        return nil
    }

    /// Caller must already be on `queue`.
    private func saveUnlocked(_ tokens: SpotifyTokenSet) throws {
        let payload: [String: String] = [
            "access_token": tokens.accessToken,
            "refresh_token": tokens.refreshToken,
            "expires_at": String(tokens.expiresAt.timeIntervalSince1970),
        ]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [])
        let json = String(decoding: data, as: UTF8.self)
        try keychain.set(json, forKey: Keys.blob)
        keychain.removeAll(keys: [Keys.access, Keys.refresh, Keys.expires])
        cached = tokens
    }

    private func decodeBlob(_ json: String) -> SpotifyTokenSet? {
        guard
            let data = json.data(using: .utf8),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let access = root["access_token"] as? String,
            let refresh = root["refresh_token"] as? String,
            let expiresRaw = root["expires_at"] as? String,
            let expires = Double(expiresRaw)
        else { return nil }
        return SpotifyTokenSet(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: Date(timeIntervalSince1970: expires)
        )
    }
}
