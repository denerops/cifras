import Foundation

public final class SpotifyTokenStore: @unchecked Sendable {
    private let keychain: KeychainStore
    private let queue = DispatchQueue(label: "br.com.maccifras.spotify.tokens")

    private enum Keys {
        static let access = "access_token"
        static let refresh = "refresh_token"
        static let expires = "expires_at"
    }

    public init(keychain: KeychainStore = KeychainStore()) {
        self.keychain = keychain
    }

    public func load() -> SpotifyTokenSet? {
        queue.sync {
            do {
                guard
                    let access = try keychain.string(forKey: Keys.access),
                    let refresh = try keychain.string(forKey: Keys.refresh),
                    let expiresRaw = try keychain.string(forKey: Keys.expires),
                    let expires = Double(expiresRaw)
                else { return nil }
                return SpotifyTokenSet(
                    accessToken: access,
                    refreshToken: refresh,
                    expiresAt: Date(timeIntervalSince1970: expires)
                )
            } catch {
                return nil
            }
        }
    }

    public func save(_ tokens: SpotifyTokenSet) throws {
        try queue.sync {
            try keychain.set(tokens.accessToken, forKey: Keys.access)
            try keychain.set(tokens.refreshToken, forKey: Keys.refresh)
            try keychain.set(String(tokens.expiresAt.timeIntervalSince1970), forKey: Keys.expires)
        }
    }

    public func clear() {
        queue.sync {
            keychain.removeAll(keys: [Keys.access, Keys.refresh, Keys.expires])
        }
    }
}
