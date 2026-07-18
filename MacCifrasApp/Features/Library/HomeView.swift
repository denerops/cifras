import SwiftUI
import MacCifrasCore

struct HomeView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header

                    if model.recentSongs.isEmpty && model.artists.isEmpty {
                        emptyLibrary
                    } else {
                        if !model.recentSongs.isEmpty {
                            section(title: "Recentes") {
                                LazyVStack(spacing: 0) {
                                    ForEach(model.recentSongs) { song in
                                        SongRow(song: song) {
                                            model.openStoredSong(song)
                                        }
                                        if song.id != model.recentSongs.last?.id {
                                            Divider().opacity(0.35).padding(.leading, 12)
                                        }
                                    }
                                }
                                .padding(.vertical, 4)
                                .glassEffect(.regular, in: .rect(cornerRadius: 16))
                            }
                        }

                        if !model.artists.isEmpty {
                            section(title: "Artistas") {
                                LazyVStack(spacing: 0) {
                                    ForEach(model.artists) { artist in
                                        ArtistRow(model: model, artist: artist) {
                                            model.openArtist(artist)
                                        }
                                        if artist.id != model.artists.last?.id {
                                            Divider().opacity(0.35).padding(.leading, 12)
                                        }
                                    }
                                }
                                .padding(.vertical, 4)
                                .glassEffect(.regular, in: .rect(cornerRadius: 16))
                            }
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Biblioteca")
                    .font(.largeTitle.weight(.semibold))
                Text("Cifras salvas neste Mac · ⌘V para colar um link")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await model.pasteAndOpen() }
            } label: {
                Label("Colar link", systemImage: "doc.on.clipboard")
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
    }

    private var emptyLibrary: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Nenhuma cifra salva ainda")
                .font(.title3.weight(.medium))
            Text("Cole um link do Cifra Club para começar. Tudo fica salvo localmente.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Colar agora") {
                Task { await model.pasteAndOpen() }
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .padding(.vertical, 40)
    }

    @ViewBuilder
    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.semibold))
            content()
        }
    }
}

struct SongRow: View {
    let song: StoredSongSummary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(song.artistName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !song.key.isEmpty {
                    Text(song.key)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ArtistRow: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist
    let action: () -> Void

    private var resolved: StoredArtist {
        model.artists.first(where: { $0.id == artist.id }) ?? artist
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ArtistAvatar(name: resolved.name, imageURL: resolved.imageURL, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(resolved.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(
                        resolved.listCount == 1
                            ? "1 música"
                            : "\(resolved.listCount) músicas"
                    )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: artist.id) {
            await model.ensureArtistArtwork(artist)
        }
    }
}
