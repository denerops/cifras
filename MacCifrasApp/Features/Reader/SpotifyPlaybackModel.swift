import AppKit
import Foundation
import MacCifrasCore
import Observation
import os.log

private let log = Logger(subsystem: "br.com.maccifras.app", category: "SpotifyPlayback")

@MainActor
@Observable
final class SpotifyPlaybackModel {
    static let seekStepMs = 10_000

    var isConnected = false
    var resolvedTrack: SpotifyTrack?
    var isPlaying = false
    var progressMs = 0
    var isBusy = false
    var isSearching = false
    var statusMessage: String?
    var errorMessage: String?

    private let client = SpotifyClient()
    private let tokenStore = SpotifyTokenStore.shared
    private let authController = SpotifyAuthController()
    private var pollTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var boundSongID: String?
    private var playIssuedAt: Date?
    private var pinnedDeviceID: String?

    var durationMs: Int {
        max(resolvedTrack?.durationMs ?? 0, 0)
    }

    var progressFraction: Double {
        guard durationMs > 0 else { return 0 }
        return min(max(Double(progressMs) / Double(durationMs), 0), 1)
    }

    init() {
        isConnected = tokenStore.load() != nil
        pinnedDeviceID = SpotifyConfig.loadPinnedDevice()?.id
    }

    func bind(song: SongDocument?) {
        let id = song?.id
        guard id != boundSongID else { return }
        boundSongID = id
        resolvedTrack = nil
        isPlaying = false
        progressMs = 0
        errorMessage = nil
        statusMessage = nil
        stopPolling()
        playIssuedAt = nil

        guard let song else { return }
        guard isConnected else {
            statusMessage = SpotifyConfig.hasClientID
                ? "Conecte o Spotify para tocar a música."
                : "Configure o Client ID do Spotify para conectar."
            return
        }
        searchTask?.cancel()
        searchTask = Task { await search(for: song) }
    }

    func connect(andSearch song: SongDocument?) async {
        errorMessage = nil
        statusMessage = "Aguardando autorização no navegador…"
        isBusy = true
        defer {
            isBusy = false
            if statusMessage == "Aguardando autorização no navegador…" {
                statusMessage = nil
            }
        }
        do {
            log.info("connect() begin")
            let tokens = try await authController.connect()
            try tokenStore.save(tokens)
            isConnected = true
            statusMessage = nil
            errorMessage = nil
            log.info("connect() success — searching track")
            await refreshAfterConnect(song: song)
        } catch is CancellationError {
            log.info("connect() cancelled")
            isConnected = tokenStore.load() != nil
        } catch {
            log.error("connect() failed: \(error.localizedDescription, privacy: .public)")
            isConnected = tokenStore.load() != nil
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func disconnect() {
        tokenStore.clear()
        isConnected = false
        resolvedTrack = nil
        isPlaying = false
        progressMs = 0
        stopPolling()
        playIssuedAt = nil
        statusMessage = "Conecte o Spotify para tocar a música."
        errorMessage = nil
    }

    func handleOAuthCallback(_ url: URL) async {
        log.info("handleOAuthCallback")
        // Prefer waking a waiting connect(); otherwise complete in this process.
        _ = authController.handleOpenURL(url)
    }

    func togglePlay() async {
        errorMessage = nil
        guard let track = resolvedTrack else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let token = try await validAccessToken()
            if isPlaying {
                try await client.pause(deviceID: pinnedDeviceID, accessToken: token)
                isPlaying = false
                playIssuedAt = nil
                stopPolling()
            } else {
                try await resumeOrStart(uri: track.uri, accessToken: token)
                isPlaying = true
                startPolling()
            }
        } catch {
            mapPlaybackError(error)
        }
    }

    func seekBy(deltaMs: Int) async {
        await seekTo(positionMs: progressMs + deltaMs)
    }

    /// Pause Spotify when leaving the reader (Connect keeps playing otherwise).
    func stopPlayback() async {
        guard isPlaying || resolvedTrack != nil else {
            stopPolling()
            isPlaying = false
            return
        }
        do {
            let token = try await validAccessToken()
            if isPlaying {
                try await client.pause(deviceID: pinnedDeviceID, accessToken: token)
            }
        } catch {
            // Best-effort stop — still clear local transport state.
        }
        isPlaying = false
        stopPolling()
        playIssuedAt = nil
    }

    func seekTo(positionMs: Int) async {
        errorMessage = nil
        guard resolvedTrack != nil else { return }
        let target = min(max(positionMs, 0), durationMs)
        let previous = progressMs
        progressMs = target
        isBusy = true
        defer { isBusy = false }
        do {
            let token = try await validAccessToken()
            try await client.seek(positionMs: target, deviceID: pinnedDeviceID, accessToken: token)
            if isPlaying { startPolling() }
        } catch {
            progressMs = previous
            mapPlaybackError(error)
        }
    }

    func refreshAfterConnect(song: SongDocument?) async {
        boundSongID = nil
        resolvedTrack = nil
        isPlaying = false
        progressMs = 0
        errorMessage = nil
        statusMessage = nil
        stopPolling()
        playIssuedAt = nil
        guard let song else { return }
        boundSongID = song.id
        await search(for: song)
    }

    // MARK: - Private

    private func resumeOrStart(uri: String, accessToken: String) async throws {
        var positionMs = 0
        if let state = try? await client.playbackState(accessToken: accessToken),
           state.trackURI == uri
        {
            positionMs = state.progressMs
            progressMs = positionMs
        } else {
            progressMs = 0
        }
        try await startPlayback(uri: uri, positionMs: positionMs, accessToken: accessToken)
    }

    private func startPlayback(uri: String, positionMs: Int, accessToken: String) async throws {
        let device = try await resolveLocalDevice(accessToken: accessToken)
        SpotifyConfig.savePinnedDevice(id: device.id, name: device.name)
        pinnedDeviceID = device.id
        playIssuedAt = Date()
        log.info("play() on \(device.name, privacy: .public) (\(device.id, privacy: .public))")

        var lastError: Error = SpotifyError.playbackDidNotStart
        for attempt in 0..<2 {
            do {
                try await client.startTrack(
                    uri: uri,
                    positionMs: positionMs,
                    on: device,
                    accessToken: accessToken
                )
                if await confirmedPlaying(uri: uri, deviceID: device.id, accessToken: accessToken) {
                    return
                }
                lastError = SpotifyError.playbackDidNotStart
            } catch SpotifyError.noActiveDevice {
                lastError = isSpotifyAppRunning
                    ? SpotifyError.playbackDidNotStart
                    : SpotifyError.noActiveDevice
            } catch {
                lastError = error
                break
            }
            if attempt == 0 {
                try await Task.sleep(for: .milliseconds(400))
            }
        }
        playIssuedAt = nil
        throw lastError
    }

    private func resolveLocalDevice(accessToken: String) async throws -> SpotifyDevice {
        let pin = SpotifyConfig.loadPinnedDevice()
        if let device = try await listedDevice(accessToken: accessToken, pin: pin) {
            return device
        }
        if devicesIndicatePrivateSession(try await client.listDevices(accessToken: accessToken)) {
            throw SpotifyError.privateSession
        }
        if isSpotifyAppRunning {
            for _ in 0..<8 {
                try await Task.sleep(for: .milliseconds(350))
                if let device = try await listedDevice(accessToken: accessToken, pin: pin) {
                    return device
                }
            }
            throw SpotifyError.playbackDidNotStart
        }
        openSpotifyAppInBackground()
        for _ in 0..<10 {
            try await Task.sleep(for: .milliseconds(400))
            if let device = try await listedDevice(accessToken: accessToken, pin: pin) {
                return device
            }
        }
        throw SpotifyError.noActiveDevice
    }

    private func listedDevice(
        accessToken: String,
        pin: (id: String, name: String)?
    ) async throws -> SpotifyDevice? {
        let listed = try await client.listDevices(accessToken: accessToken)
        let player = try? await client.playbackState(accessToken: accessToken)
        let merged = SpotifyClient.mergeDevices(listed, player: player?.device)
        return pickDevice(from: merged, pin: pin)
    }

    private func devicesIndicatePrivateSession(_ devices: [SpotifyDevice]) -> Bool {
        devices.contains { $0.isComputer && $0.isPrivateSession }
    }

    private var isSpotifyAppRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.spotify.client" }
    }

    private func pickDevice(
        from devices: [SpotifyDevice],
        pin: (id: String, name: String)?
    ) -> SpotifyDevice? {
        SpotifyClient.resolvePlaybackDevice(
            in: devices,
            pinnedID: pin?.id ?? pinnedDeviceID,
            pinnedName: pin?.name,
            preferringType: SpotifyConfig.preferredDeviceType,
            preferringName: SpotifyConfig.localComputerName
        )
    }

    private func confirmedPlaying(uri: String, deviceID: String, accessToken: String) async -> Bool {
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(250))
            guard let state = try? await client.playbackState(accessToken: accessToken) else {
                continue
            }
            let onThisDevice = state.deviceID == nil || state.deviceID == deviceID
            if state.isPlaying, onThisDevice, state.trackURI == nil || state.trackURI == uri {
                progressMs = state.progressMs
                return true
            }
            if onThisDevice, state.trackURI == uri, !state.isPlaying {
                try? await client.resume(deviceID: deviceID, accessToken: accessToken)
            }
        }
        return false
    }

    /// Launch Spotify without activating it, so it can register as a Connect device.
    private func openSpotifyAppInBackground() {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
            NSWorkspace.shared.openApplication(at: appURL, configuration: config)
            return
        }
        guard let url = URL(string: "spotify:") else { return }
        NSWorkspace.shared.open(url, configuration: config)
    }

    private func search(for song: SongDocument) async {
        isSearching = true
        statusMessage = nil
        errorMessage = nil
        defer { isSearching = false }
        do {
            let token = try await validAccessToken()
            let track = try await client.searchTrack(
                title: song.title,
                artist: song.artist,
                accessToken: token
            )
            guard !Task.isCancelled else { return }
            resolvedTrack = track
            let state = try? await client.playbackState(accessToken: token)
            if let state, state.trackURI == track.uri, state.isPlaying,
               pinnedDeviceID == nil || state.deviceID == pinnedDeviceID
            {
                isPlaying = true
                progressMs = state.progressMs
                startPolling()
            } else {
                progressMs = 0
            }
        } catch {
            resolvedTrack = nil
            if let spotify = error as? SpotifyError {
                errorMessage = spotify.errorDescription
                if case .notAuthorized = spotify {
                    isConnected = false
                }
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func validAccessToken() async throws -> String {
        guard var tokens = tokenStore.load() else {
            isConnected = false
            throw SpotifyError.notAuthorized
        }
        if tokens.isExpired {
            guard let clientID = SpotifyConfig.clientID() else {
                throw SpotifyError.missingClientID
            }
            let auth = SpotifyAuthSession(clientID: clientID)
            do {
                tokens = try await auth.refresh(using: tokens.refreshToken)
                try tokenStore.save(tokens)
            } catch {
                tokenStore.clear()
                isConnected = false
                throw SpotifyError.notAuthorized
            }
        }
        isConnected = true
        return tokens.accessToken
    }

    private func mapPlaybackError(_ error: Error) {
        log.error("Spotify playback error: \(error.localizedDescription, privacy: .public)")
        if let spotify = error as? SpotifyError {
            errorMessage = spotify.errorDescription
            if case .notAuthorized = spotify {
                isConnected = false
            }
            return
        }
        errorMessage = error.localizedDescription
    }

    private func startPolling() {
        stopPolling()
        startTicking()
        pollTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1500))
                guard !Task.isCancelled else { break }
                await pollOnce()
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
        stopTicking()
    }

    private func startTicking() {
        stopTicking()
        tickTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, isPlaying else { break }
                let next = progressMs + 250
                progressMs = durationMs > 0 ? min(next, durationMs) : next
            }
        }
    }

    private func stopTicking() {
        tickTask?.cancel()
        tickTask = nil
    }

    private func pollOnce() async {
        do {
            let token = try await validAccessToken()
            let state = try await client.playbackState(accessToken: token)
            let expectingURI = resolvedTrack?.uri
            if !SpotifyClient.shouldApplyPolledState(
                state,
                expectingURI: expectingURI,
                expectingDeviceID: pinnedDeviceID,
                playIssuedAt: playIssuedAt
            ) {
                return
            }
            playIssuedAt = nil

            guard let state else {
                if isPlaying {
                    isPlaying = false
                    errorMessage = SpotifyError.noActiveDevice.errorDescription
                    stopPolling()
                }
                return
            }
            if let pinned = pinnedDeviceID, let deviceID = state.deviceID, deviceID != pinned {
                isPlaying = false
                stopPolling()
                return
            }
            if state.isPrivateSession {
                isPlaying = false
                errorMessage = SpotifyError.privateSession.errorDescription
                stopPolling()
                return
            }
            isPlaying = state.isPlaying
            progressMs = state.progressMs
            if state.isPlaying {
                if tickTask == nil { startTicking() }
            } else {
                stopPolling()
            }
        } catch {
            if error is SpotifyError {
                stopPolling()
            }
        }
    }
}
