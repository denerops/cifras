import Foundation

/// Survives app relaunch / second instance so the OAuth redirect can finish
/// even when Launch Services delivers `maccifras://` to a new process.
public struct SpotifyPendingOAuth: Codable, Equatable, Sendable {
    public var verifier: String
    public var challenge: String
    public var state: String
    public var createdAt: Date

    public init(verifier: String, challenge: String, state: String, createdAt: Date = Date()) {
        self.verifier = verifier
        self.challenge = challenge
        self.state = state
        self.createdAt = createdAt
    }

    public var pkce: SpotifyPKCEChallenge {
        SpotifyPKCEChallenge(verifier: verifier, challenge: challenge, state: state)
    }

    public var isFresh: Bool {
        Date().timeIntervalSince(createdAt) < 10 * 60
    }
}

public final class SpotifyPendingOAuthStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "spotify.pending_oauth"
    private let queue = DispatchQueue(label: "br.com.maccifras.spotify.pending")

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func save(_ pending: SpotifyPendingOAuth) {
        queue.sync {
            if let data = try? JSONEncoder().encode(pending) {
                defaults.set(data, forKey: key)
            }
        }
    }

    public func load() -> SpotifyPendingOAuth? {
        queue.sync {
            guard let data = defaults.data(forKey: key),
                  let pending = try? JSONDecoder().decode(SpotifyPendingOAuth.self, from: data),
                  pending.isFresh
            else { return nil }
            return pending
        }
    }

    public func clear() {
        queue.sync {
            defaults.removeObject(forKey: key)
        }
    }
}
