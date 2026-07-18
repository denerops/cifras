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

    private static let keychain = KeychainStore(service: "br.com.maccifras.spotify")
    private static let keychainClientIDKey = "client_id"

    /// Resolution order: env → Keychain (saved in-app) → Info.plist.
    public static func clientID(from bundle: Bundle = .main) -> String? {
        if let env = ProcessInfo.processInfo.environment[environmentKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty
        {
            return env
        }
        if let stored = try? keychain.string(forKey: keychainClientIDKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !stored.isEmpty
        {
            return stored
        }
        let raw = (bundle.object(forInfoDictionaryKey: clientIDKey) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, !raw.isEmpty else { return nil }
        return raw
    }

    public static var hasClientID: Bool {
        clientID() != nil
    }

    public static func saveClientID(_ value: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            keychain.remove(forKey: keychainClientIDKey)
            return
        }
        try keychain.set(trimmed, forKey: keychainClientIDKey)
    }

    public static func clearStoredClientID() {
        keychain.remove(forKey: keychainClientIDKey)
    }
}
