import AppKit
import SwiftUI
import MacCifrasCore

struct SpotifyMiniPlayerView: View {
    @Bindable var playback: SpotifyPlaybackModel
    var song: SongDocument?
    var onConnect: () -> Void

    @State private var artImage: NSImage?
    @State private var isConfiguringClientID = false
    @State private var draftClientID = ""
    @State private var configError: String?

    var body: some View {
        HStack(spacing: 12) {
            artwork
            textColumn
            Spacer(minLength: 8)
            trailingControls
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 520)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
        .padding(.leading, 16)
        .padding(.bottom, 14)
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
                    AppTheme.mist
                    Image(systemName: "music.note")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 44, height: 44)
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
            Button {
                Task { await playback.togglePlay() }
            } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3.weight(.semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .disabled(playback.isBusy)
            .help(playback.isPlaying ? "Pausar" : "Tocar no Spotify")

            Menu {
                Button("Trocar Client ID…") {
                    draftClientID = SpotifyConfig.clientID() ?? ""
                    configError = nil
                    isConfiguringClientID = true
                }
                Button("Desconectar Spotify", role: .destructive) {
                    playback.disconnect()
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 28)
        } else if playback.isSearching || playback.isBusy {
            ProgressView()
                .controlSize(.small)
        } else {
            Menu {
                Button("Trocar Client ID…") {
                    draftClientID = SpotifyConfig.clientID() ?? ""
                    configError = nil
                    isConfiguringClientID = true
                }
                Button("Desconectar Spotify", role: .destructive) {
                    playback.disconnect()
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 28)
        }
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
}
