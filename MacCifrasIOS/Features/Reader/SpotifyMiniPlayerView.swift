import MacCifrasCore
import SwiftUI
import UIKit

/// Compact fixed bottom Spotify bar; docks to a trailing “ear” (arrow only).
struct SpotifyMiniPlayerView: View {
    enum Chrome: Equatable {
        case bar
        case dock
    }

    @Bindable var playback: SpotifyPlaybackModel
    var song: SongDocument?
    var onConnect: () -> Void
    var chrome: Chrome
    @Binding var isDocked: Bool

    @State private var artImage: UIImage?
    @State private var scrubProgressMs: Int?
    @State private var isConfiguringClientID = false
    @State private var draftClientID = ""
    @State private var configError: String?

    private var displayedProgressMs: Int {
        scrubProgressMs ?? playback.progressMs
    }

    private var displayedProgressFraction: Double {
        guard playback.durationMs > 0 else { return 0 }
        return min(max(Double(displayedProgressMs) / Double(playback.durationMs), 0), 1)
    }

    var body: some View {
        Group {
            switch chrome {
            case .bar:
                expandedBar
            case .dock:
                dockedEar
            }
        }
        .animation(.smooth(duration: 0.18), value: playback.isPlaying)
        .task(id: playback.resolvedTrack?.albumArtURL?.absoluteString) {
            await loadArt()
        }
        .sheet(isPresented: $isConfiguringClientID) {
            clientIDSheet
        }
    }

    // MARK: - Expanded (compact fixed bar)

    private var expandedBar: some View {
        HStack(alignment: .center, spacing: 10) {
            hideButton

            artwork(size: 44, cornerRadius: 8)

            VStack(alignment: .leading, spacing: 4) {
                textColumn
                if playback.resolvedTrack != nil {
                    progressLine
                        .frame(maxWidth: 160, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailingControls
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .safeAreaPadding(.bottom)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LibraryAtmosphere.screen
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var hideButton: some View {
        Button {
            withAnimation(.smooth(duration: 0.28)) {
                isDocked = true
            }
        } label: {
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Ocultar player")
        .accessibilityHint("Recolhe o player para a borda direita")
    }

    // MARK: - Docked ear (arrow only)

    private var dockedEar: some View {
        Button {
            withAnimation(.smooth(duration: 0.28)) {
                isDocked = false
            }
        } label: {
            Image(systemName: "chevron.left")
                .font(.body.weight(.bold))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 56)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(AppTheme.mist)
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 14,
                bottomLeadingRadius: 14,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0,
                style: .continuous
            )
        )
        .glassEffect(
            .regular.interactive(),
            in: UnevenRoundedRectangle(
                topLeadingRadius: 14,
                bottomLeadingRadius: 14,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0,
                style: .continuous
            )
        )
        .accessibilityLabel("Mostrar player Spotify")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Shared pieces

    private func artwork(size: CGFloat, cornerRadius: CGFloat) -> some View {
        Group {
            if let artImage {
                Image(uiImage: artImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    AppTheme.mist.opacity(0.85)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.38, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private var textColumn: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let track = playback.resolvedTrack {
                Text(track.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if let error = playback.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                } else {
                    Text(track.artistName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if playback.isSearching {
                Text("Buscando…")
                    .font(.subheadline.weight(.medium))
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
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(song?.artist ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var progressLine: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let filled = width * displayedProgressFraction
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: 2)
                Capsule()
                    .fill(AppTheme.accent.opacity(0.9))
                    .frame(width: max(filled, displayedProgressFraction > 0 ? 2 : 0), height: 2)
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
        .frame(height: 10)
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
                transportButton(systemName: "gobackward.10") {
                    await playback.seekBy(deltaMs: -SpotifyPlaybackModel.seekStepMs)
                }
                .accessibilityLabel("Voltar 10s")

                transportButton(
                    systemName: playback.isPlaying ? "pause.fill" : "play.fill"
                ) {
                    await playback.togglePlay()
                }
                .accessibilityLabel(playback.isPlaying ? "Pausar" : "Tocar no Spotify")

                transportButton(systemName: "goforward.10") {
                    await playback.seekBy(deltaMs: SpotifyPlaybackModel.seekStepMs)
                }
                .accessibilityLabel("Avançar 10s")
            }
        } else if playback.isSearching || playback.isBusy {
            ProgressView()
                .controlSize(.small)
        }
    }

    private func transportButton(
        systemName: String,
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
    }

    private var clientIDSheet: some View {
        NavigationStack {
            Form {
                Section {
                    Text(
                        "1. Crie um app em developer.spotify.com/dashboard\n"
                            + "2. Em Settings, adicione o Redirect URI:\n"
                            + "   maccifras://spotify/callback\n"
                            + "3. Cole o Client ID abaixo (não precisa de Client Secret)."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }

                Section("Client ID") {
                    TextField("Client ID", text: $draftClientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                }

                if let configError {
                    Section {
                        Text(configError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button("Abrir Dashboard") {
                        UIApplication.shared.open(SpotifyConfig.dashboardURL)
                    }
                }
            }
            .navigationTitle("Spotify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        isConfiguringClientID = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        saveClientID()
                    }
                    .disabled(draftClientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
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
}
