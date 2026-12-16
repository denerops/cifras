import AppKit
import SwiftUI
import MacCifrasCore

struct SpotifyMiniPlayerView: View {
    @Bindable var playback: SpotifyPlaybackModel
    var song: SongDocument?
    var onConnect: () -> Void

    @State private var artImage: NSImage?
    @State private var isHovering = false
    @State private var scrubProgressMs: Int?
    @State private var isConfiguringClientID = false
    @State private var draftClientID = ""
    @State private var configError: String?

    private var showsSeekControls: Bool {
        playback.isPlaying && isHovering && playback.resolvedTrack != nil
    }

    private var displayedProgressMs: Int {
        scrubProgressMs ?? playback.progressMs
    }

    private var displayedProgressFraction: Double {
        guard playback.durationMs > 0 else { return 0 }
        return min(max(Double(displayedProgressMs) / Double(playback.durationMs), 0), 1)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            artwork
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 10) {
                    textColumn
                    Spacer(minLength: 8)
                    trailingControls
                }
                if playback.resolvedTrack != nil {
                    progressRow
                }
            }
        }
        .padding(.trailing, 16)
        .padding(.bottom, 14)
        .frame(maxWidth: 340, alignment: .trailing)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(playerAccessibilityLabel)
        .onHover { isHovering = $0 }
        .animation(.smooth(duration: 0.18), value: showsSeekControls)
        .animation(.smooth(duration: 0.18), value: playback.isPlaying)
        .task(id: playback.resolvedTrack?.albumArtURL?.absoluteString) {
            await loadArt()
        }
        .sheet(isPresented: $isConfiguringClientID) {
            clientIDSheet
        }
    }

    private var artwork: some View {
        Group {
            if let artImage {
                Image(nsImage: artImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    AppTheme.mist.opacity(0.85)
                    Image(systemName: "music.note")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private var textColumn: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let track = playback.resolvedTrack {
                Text(track.name)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                if let error = playback.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                        .help(error)
                } else {
                    Text(track.artistName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if playback.isSearching {
                Text("Buscando no Spotify…")
                    .font(.callout.weight(.medium))
                Text(song.map { "\($0.artist) — \($0.title)" } ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if let error = playback.errorMessage {
                Text(error)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            } else if let status = playback.statusMessage {
                Text(status)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            } else {
                Text(song?.title ?? "Spotify")
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Text(song?.artist ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var progressRow: some View {
        HStack(spacing: 8) {
            Text(Self.formatTime(displayedProgressMs))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)

            GeometryReader { geo in
                let width = geo.size.width
                let filled = width * displayedProgressFraction
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 3)
                    Capsule()
                        .fill(AppTheme.accent.opacity(0.9))
                        .frame(width: max(filled, displayedProgressFraction > 0 ? 3 : 0), height: 3)
                }
                .frame(maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard playback.durationMs > 0 else { return }
                            let ratio = min(max(value.location.x / width, 0), 1)
                            scrubProgressMs = Int(ratio * Double(playback.durationMs))
                        }
                        .onEnded { value in
                            guard playback.durationMs > 0 else {
                                scrubProgressMs = nil
                                return
                            }
                            let ratio = min(max(value.location.x / width, 0), 1)
                            let target = Int(ratio * Double(playback.durationMs))
                            scrubProgressMs = target
                            Task {
                                await playback.seekTo(positionMs: target)
                                scrubProgressMs = nil
                            }
                        }
                )
            }
            .frame(height: 14)

            Text(Self.formatTime(playback.durationMs))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var trailingControls: some View {
        if !SpotifyConfig.hasClientID {
            Button("Configurar") {
                draftClientID = ""
                configError = nil
                isConfiguringClientID = true
            }
            .buttonStyle(.glassProminent)
            .controlSize(.small)
        } else if !playback.isConnected {
            Button(playback.isBusy ? "…" : "Conectar") {
                onConnect()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.small)
            .disabled(playback.isBusy)
        } else if playback.resolvedTrack != nil {
            HStack(spacing: 6) {
                if showsSeekControls {
                    transportButton(
                        systemName: "gobackward.10",
                        help: "Voltar 10s"
                    ) {
                        await playback.seekBy(deltaMs: -SpotifyPlaybackModel.seekStepMs)
                    }
                    .transition(.scale.combined(with: .opacity))
                }

                transportButton(
                    systemName: playback.isPlaying ? "pause.fill" : "play.fill",
                    help: playback.isPlaying ? "Pausar" : "Tocar no Spotify"
                ) {
                    await playback.togglePlay()
                }

                if showsSeekControls {
                    transportButton(
                        systemName: "goforward.10",
                        help: "Avançar 10s"
                    ) {
                        await playback.seekBy(deltaMs: SpotifyPlaybackModel.seekStepMs)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
        } else if playback.isSearching || playback.isBusy {
            ProgressView()
                .controlSize(.small)
        }
    }

    private func transportButton(
        systemName: String,
        help: String,
        action: @escaping @MainActor () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(playback.isBusy)
        .help(help)
        .accessibilityLabel(help)
    }

    private var playerAccessibilityLabel: String {
        if let track = playback.resolvedTrack {
            let state = playback.isPlaying ? "tocando" : "pausado"
            return "Spotify, \(track.name), \(track.artistName), \(state)"
        }
        if let error = playback.errorMessage {
            return "Spotify, \(error)"
        }
        return "Spotify"
    }

    private var clientIDSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Client ID do Spotify")
                .font(.title3.weight(.semibold))

            Text(
                "1. Crie um app em developer.spotify.com/dashboard\n"
                    + "2. Em Settings, adicione o Redirect URI:\n"
                    + "   maccifras://spotify/callback\n"
                    + "3. Cole o Client ID abaixo (não precisa de Client Secret)."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            TextField("Client ID", text: $draftClientID)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())

            if let configError {
                Text(configError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Button("Abrir Dashboard") {
                    NSWorkspace.shared.open(SpotifyConfig.dashboardURL)
                }
                Spacer()
                Button("Cancelar") {
                    isConfiguringClientID = false
                }
                .keyboardShortcut(.cancelAction)
                Button("Salvar") {
                    saveClientID()
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(draftClientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 480)
        .background(AppTheme.canvas)
    }

    private func saveClientID() {
        do {
            try SpotifyConfig.saveClientID(draftClientID)
            isConfiguringClientID = false
            playback.statusMessage = "Conecte o Spotify para tocar a música."
            playback.errorMessage = nil
        } catch {
            configError = error.localizedDescription
        }
    }

    private func loadArt() async {
        guard let url = playback.resolvedTrack?.albumArtURL else {
            artImage = nil
            return
        }
        if let cached = ArtistImageCache.image(for: url) {
            artImage = cached
            return
        }
        artImage = await ArtistImageCache.image(from: url)
    }

    private static func formatTime(_ ms: Int) -> String {
        let totalSeconds = max(ms, 0) / 1000
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
