import Foundation
#if os(macOS)
import SystemConfiguration
#endif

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

    /// Connect device type to wake first (desktop on Mac, phone on iOS).
    public static var preferredDeviceType: String {
        #if os(macOS)
        "Computer"
        #else
        "Smartphone"
        #endif
    }

    /// System computer name, used to match this Mac's Spotify Connect device.
    public static var localComputerName: String? {
        #if os(macOS)
        if let name = SCDynamicStoreCopyComputerName(nil, nil) as String?, !name.isEmpty {
            return name
        }
        return Host.current().localizedName
        #else
        return nil
        #endif
    }

    private static let pinnedDeviceIDKey = "spotify.pinnedDeviceID"
    private static let pinnedDeviceNameKey = "spotify.pinnedDeviceName"

    public static func loadPinnedDevice() -> (id: String, name: String)? {
        let id = UserDefaults.standard.string(forKey: pinnedDeviceIDKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !id.isEmpty else { return nil }
        let name = UserDefaults.standard.string(forKey: pinnedDeviceNameKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (id, name)
    }

    public static func savePinnedDevice(id: String, name: String) {
        UserDefaults.standard.set(id, forKey: pinnedDeviceIDKey)
        UserDefaults.standard.set(name, forKey: pinnedDeviceNameKey)
    }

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

    /// Resolution order: env → UserDefaults → Info.plist.
    public static func clientID(from bundle: Bundle = .main) -> String? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let cachedClientID { return cachedClientID }

        // Delete-only: never SecItemCopyMatching — that re-prompts on ad-hoc rebuilds.
        legacyKeychain.remove(forKey: legacyKeychainClientIDKey)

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

        let raw = (bundle.object(forInfoDictionaryKey: clientIDKey) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, !raw.isEmpty else { return nil }
        return raw
    }
}
