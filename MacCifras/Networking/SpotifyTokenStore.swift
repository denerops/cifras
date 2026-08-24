import Foundation

/// Persists Spotify OAuth tokens inside the app sandbox.
///
/// macOS ad-hoc debug builds change code signature every rebuild; the login
/// Keychain ACL is tied to that signature, so SecItem reads keep prompting
/// ("wants to use your confidential information…"). Application Support is
/// already isolated by the sandbox and does not use that ACL.
public final class SpotifyTokenStore: @unchecked Sendable {
    public static let shared = SpotifyTokenStore()

    private let keychain: KeychainStore
    private let fileURL: URL
    private let queue = DispatchQueue(label: "br.com.maccifras.spotify.tokens")
    private var cached: SpotifyTokenSet?

    private enum Keys {
        static let blob = "token_set"
        static let access = "access_token"
        static let refresh = "refresh_token"
        static let expires = "expires_at"
        /// After one migration attempt, never touch Keychain again (avoids re-prompts).
        static let keychainRetired = "spotify.tokens.keychainRetired"
    }

    public init(
        keychain: KeychainStore = KeychainStore(),
        fileURL: URL? = nil
    ) {
        self.keychain = keychain
        self.fileURL = fileURL ?? (try? Self.defaultFileURL())
            ?? FileManager.default.temporaryDirectory
                .appendingPathComponent("mac-cifras-spotify-tokens.json")
    }

    public func load() -> SpotifyTokenSet? {
        queue.sync {
            if let cached { return cached }
            if let loaded = readFromDisk() {
                // Drop orphaned Keychain copies without reading (no prompt).
                if !UserDefaults.standard.bool(forKey: Keys.keychainRetired) {
                    retireKeychainItems()
                }
                cached = loaded
                return loaded
            }
            let loaded = migrateFromKeychainIfNeeded()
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
            try? FileManager.default.removeItem(at: fileURL)
            retireKeychainItems()
            cached = nil
        }
    }

    /// Access token for Web API calls, refreshing when needed. `nil` if the user is not connected.
    public func validAccessToken() async -> String? {
        guard var tokens = load() else { return nil }
        if tokens.isExpired {
            guard let clientID = SpotifyConfig.clientID() else { return nil }
            do {
                tokens = try await SpotifyAuthSession(clientID: clientID).refresh(using: tokens.refreshToken)
                try save(tokens)
            } catch {
                return nil
            }
        }
        return tokens.accessToken
    }

    // MARK: - Private

    private static func defaultFileURL() throws -> URL {
        let root = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = root.appendingPathComponent("MacCifras", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("spotify-tokens.json", isDirectory: false)
    }

    private func readFromDisk() -> SpotifyTokenSet? {
        guard
            let data = try? Data(contentsOf: fileURL),
            let json = String(data: data, encoding: .utf8)
        else { return nil }
        return decodeBlob(json)
    }

    private func migrateFromKeychainIfNeeded() -> SpotifyTokenSet? {
        if UserDefaults.standard.bool(forKey: Keys.keychainRetired) {
            return nil
        }

        // One attempt only — Deny or empty both mark Keychain as retired.
        defer { retireKeychainItems() }

        if let json = try? keychain.string(forKey: Keys.blob),
           let tokens = decodeBlob(json)
        {
            try? saveUnlocked(tokens)
            return tokens
        }
        return nil
    }

    private func retireKeychainItems() {
        keychain.removeAll(keys: [Keys.blob, Keys.access, Keys.refresh, Keys.expires])
        UserDefaults.standard.set(true, forKey: Keys.keychainRetired)
    }

    /// Caller must already be on `queue`.
    private func saveUnlocked(_ tokens: SpotifyTokenSet) throws {
        let payload: [String: String] = [
            "access_token": tokens.accessToken,
            "refresh_token": tokens.refreshToken,
            "expires_at": String(tokens.expiresAt.timeIntervalSince1970),
        ]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [])
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: [.atomic])
        retireKeychainItems()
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
