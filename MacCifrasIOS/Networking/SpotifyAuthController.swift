import AuthenticationServices
import Foundation
import MacCifrasCore
import os.log
import UIKit

private let log = Logger(subsystem: "br.com.maccifras.ios", category: "SpotifyAuth")

/// iOS OAuth via `ASWebAuthenticationSession` + custom URL scheme callback.
@MainActor
final class SpotifyAuthController: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let pendingStore = SpotifyPendingOAuthStore()
    private let tokenStore = SpotifyTokenStore.shared
    private var session: ASWebAuthenticationSession?

    func connect() async throws -> SpotifyTokenSet {
        guard let clientID = SpotifyConfig.clientID() else {
            throw SpotifyError.missingClientID
        }

        let pkce = SpotifyAuthSession.makePKCE()
        pendingStore.save(
            SpotifyPendingOAuth(verifier: pkce.verifier, challenge: pkce.challenge, state: pkce.state)
        )

        let authURL = SpotifyAuthSession(clientID: clientID).authorizationURL(pkce: pkce)
        log.info("Starting ASWebAuthenticationSession for Spotify OAuth")

        do {
            let callbackURL = try await startSession(authURL: authURL)
            log.info("Got callback — exchanging code")
            return try await exchange(callbackURL: callbackURL)
        } catch {
            pendingStore.clear()
            throw error
        }
    }

    /// Fallback if the redirect arrives via `onOpenURL` outside an active session.
    @discardableResult
    func handleOpenURL(_ url: URL) -> Bool {
        guard IncomingURLParser.isSpotifyCallback(url) else { return false }
        log.info("Spotify openURL path=\(url.path, privacy: .public)")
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

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return key
        }
        if let any = scenes.flatMap(\.windows).first {
            return any
        }
        return ASPresentationAnchor()
    }

    // MARK: - Internals

    private func startSession(authURL: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: "maccifras"
            ) { callbackURL, error in
                Task { @MainActor in
                    self.session = nil
                }
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                    return
                }
                if let error = error as? ASWebAuthenticationSessionError,
                   error.code == .canceledLogin
                {
                    continuation.resume(throwing: SpotifyError.authorizationDenied)
                    return
                }
                continuation.resume(
                    throwing: error
                        ?? SpotifyError.transport("Não foi possível concluir o login Spotify.")
                )
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            guard session.start() else {
                self.session = nil
                continuation.resume(
                    throwing: SpotifyError.transport("Não foi possível abrir o login Spotify.")
                )
                return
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
