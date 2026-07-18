import AppKit
import Foundation
import MacCifrasCore
import os.log

private let log = Logger(subsystem: "br.com.maccifras.app", category: "SpotifyAuth")

/// macOS OAuth via the default browser + custom URL scheme.
///
/// Avoids `ASWebAuthenticationSession`, which deadlocks the main thread on macOS when
/// the redirect is delivered through `application(_:open:)`.
///
/// PKCE is persisted to `UserDefaults` so a second app instance (common when Launch
/// Services handles `maccifras://`) can still finish the token exchange.
@MainActor
final class SpotifyAuthController: NSObject {
    private let pendingStore = SpotifyPendingOAuthStore()
    private let tokenStore = SpotifyTokenStore.shared
    private var redirectContinuation: CheckedContinuation<URL, Error>?
    private var didResumeRedirect = false

    func connect() async throws -> SpotifyTokenSet {
        guard let clientID = SpotifyConfig.clientID() else {
            throw SpotifyError.missingClientID
        }

        let pkce = SpotifyAuthSession.makePKCE()
        pendingStore.save(
            SpotifyPendingOAuth(verifier: pkce.verifier, challenge: pkce.challenge, state: pkce.state)
        )
        didResumeRedirect = false
        redirectContinuation = nil

        let authURL = SpotifyAuthSession(clientID: clientID).authorizationURL(pkce: pkce)
        log.info("Opening browser for Spotify OAuth")
        guard NSWorkspace.shared.open(authURL) else {
            pendingStore.clear()
            throw SpotifyError.transport("Não foi possível abrir o navegador para login Spotify.")
        }

        do {
            let callbackURL = try await awaitRedirect(timeoutSeconds: 300)
            log.info("Got callback — exchanging code")
            return try await exchange(callbackURL: callbackURL)
        } catch is CancellationError {
            // Poll path may have finished in another instance.
            if let tokens = tokenStore.load() {
                pendingStore.clear()
                return tokens
            }
            pendingStore.clear()
            throw SpotifyError.authorizationDenied
        } catch {
            if let tokens = tokenStore.load(), pendingStore.load() == nil {
                return tokens
            }
            pendingStore.clear()
            throw error
        }
    }

    /// Called from `onOpenURL` / `application(_:open:)`.
    @discardableResult
    func handleOpenURL(_ url: URL) -> Bool {
        guard IncomingURLParser.isSpotifyCallback(url) else { return false }
        log.info("Spotify openURL path=\(url.path, privacy: .public)")

        if let continuation = redirectContinuation, !didResumeRedirect {
            didResumeRedirect = true
            redirectContinuation = nil
            log.info("Resuming waiting connect() from openURL")
            continuation.resume(returning: url)
            return true
        }

        // No waiter in this process — finish here (second instance case).
        log.info("No waiter; completing OAuth in this process")
        Task { @MainActor in
            do {
                _ = try await self.exchange(callbackURL: url)
                log.info("Background OAuth completion OK")
            } catch {
                log.error("Background OAuth completion failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        return true
    }

    func complete(callbackURL: URL) async throws -> SpotifyTokenSet {
        try await exchange(callbackURL: callbackURL)
    }

    // MARK: - Internals

    private func awaitRedirect(timeoutSeconds: TimeInterval) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            self.redirectContinuation = continuation
            self.didResumeRedirect = false

            let deadline = Date().addingTimeInterval(timeoutSeconds)
            Task { @MainActor in
                while Date() < deadline {
                    try? await Task.sleep(for: .milliseconds(400))
                    // Another instance finished: pending cleared + tokens present.
                    if self.redirectContinuation == nil { return }
                    if self.pendingStore.load() == nil, self.tokenStore.load() != nil {
                        guard let waiting = self.redirectContinuation, !self.didResumeRedirect else { return }
                        self.didResumeRedirect = true
                        self.redirectContinuation = nil
                        log.info("Detected foreign OAuth completion")
                        waiting.resume(throwing: CancellationError())
                        return
                    }
                }
                guard let waiting = self.redirectContinuation, !self.didResumeRedirect else { return }
                self.didResumeRedirect = true
                self.redirectContinuation = nil
                waiting.resume(throwing: SpotifyError.transport("Login Spotify expirou. Tente de novo."))
            }
        }
    }

    private func exchange(callbackURL: URL) async throws -> SpotifyTokenSet {
        guard let pending = pendingStore.load() else {
            log.error("Missing pending PKCE for callback")
            throw SpotifyError.invalidCallback
        }
        let (code, state) = try SpotifyAuthSession.parseCallback(callbackURL)
        guard state == pending.state else {
            log.error("OAuth state mismatch")
            throw SpotifyError.invalidCallback
        }
        guard let clientID = SpotifyConfig.clientID() else {
            throw SpotifyError.missingClientID
        }

        log.info("Exchanging authorization code")
        let tokens = try await SpotifyAuthSession(clientID: clientID)
            .exchangeCode(code, verifier: pending.verifier)
        try tokenStore.save(tokens)
        pendingStore.clear()
        log.info("Token exchange succeeded")
        return tokens
    }
}
