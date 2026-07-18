import Foundation

public enum SpotifyConfig: Sendable {
    public static let redirectURI = "maccifras://spotify/callback"
    public static let authorizeURL = URL(string: "https://accounts.spotify.com/authorize")!
    public static let tokenURL = URL(string: "https://accounts.spotify.com/api/token")!
    public static let apiBaseURL = URL(string: "https://api.spotify.com/v1")!
    public static let dashboardURL = URL(string: "https://developer.spotify.com/dashboard")!

    public static let scopes = [
        "user-read-playback-state",
        "user-modify-playback-state",
        "user-read-currently-playing",
    ].joined(separator: " ")

    /// Bundle / Info.plist key for the Spotify Developer Client ID.
    public static let clientIDKey = "SpotifyClientID"
    public static let environmentKey = "SPOTIFY_CLIENT_ID"

    private static let defaultsKey = "spotify.clientID"
    /// Legacy Keychain account — migrated to UserDefaults (Client ID is not a secret).
    private static let legacyKeychain = KeychainStore(service: "br.com.maccifras.spotify")
    private static let legacyKeychainClientIDKey = "client_id"

    private static let cacheLock = NSLock()
    // Protected by `cacheLock`; Swift 6 can't see the external synchronization.
    nonisolated(unsafe) private static var cachedClientID: String??

    /// Resolution order: env → UserDefaults → legacy Keychain → Info.plist.
    public static func clientID(from bundle: Bundle = .main) -> String? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let cachedClientID { return cachedClientID }

        let resolved = resolveClientID(from: bundle)
        cachedClientID = .some(resolved)
        return resolved
    }

    public static var hasClientID: Bool {
        clientID() != nil
    }

    public static func saveClientID(_ value: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: defaultsKey)
            cachedClientID = .some(nil)
        } else {
            UserDefaults.standard.set(trimmed, forKey: defaultsKey)
            cachedClientID = .some(trimmed)
        }
        legacyKeychain.remove(forKey: legacyKeychainClientIDKey)
    }

    public static func clearStoredClientID() {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        legacyKeychain.remove(forKey: legacyKeychainClientIDKey)
        cachedClientID = .some(nil)
    }

    // MARK: - Private

    private static func resolveClientID(from bundle: Bundle) -> String? {
        if let env = ProcessInfo.processInfo.environment[environmentKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty
        {
            return env
        }

        if let stored = UserDefaults.standard.string(forKey: defaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !stored.isEmpty
        {
            return stored
        }

        if let legacy = try? legacyKeychain.string(forKey: legacyKeychainClientIDKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !legacy.isEmpty
        {
            UserDefaults.standard.set(legacy, forKey: defaultsKey)
            legacyKeychain.remove(forKey: legacyKeychainClientIDKey)
            return legacy
        }

        let raw = (bundle.object(forInfoDictionaryKey: clientIDKey) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, !raw.isEmpty else { return nil }
        return raw
    }
}
