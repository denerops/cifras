import MacCifrasCore
import SwiftUI

struct HomeView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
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
                .padding(20)
            }
        }
        .navigationTitle("Biblioteca")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            // Root stays mounted in NavigationStack — only contribute items on the home screen
            // so the tuning fork (and + / search) don't leak onto artist/reader toolbars.
            if model.path.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button {
                            model.isOpenURLPresented = true
                        } label: {
                            Label("Abrir URL", systemImage: "link")
                        }
                        Button {
                            Task { await model.pasteAndOpen() }
                        } label: {
                            Label("Colar link", systemImage: "doc.on.clipboard")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !model.activeArtistDownloads.isEmpty {
                        ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
                    }

                    Button {
                        model.isTunerPresented = true
                    } label: {
                        Image(systemName: "tuningfork")
                    }
                    .accessibilityLabel("Afinador")

                    Button {
                        model.openSearch()
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            } else if !model.activeArtistDownloads.isEmpty {
                // Keep the download indicator visible when browsing an artist.
                ToolbarItem(placement: .topBarTrailing) {
                    ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
                }
            }
        }
    }

    private var header: some View {
        Text("Cifras salvas neste aparelho · cole um link do Cifra Club para começar")
            .font(.callout)
            .foregroundStyle(.secondary)
    }

    private var emptyLibrary: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Nenhuma cifra salva ainda")
                .font(.title3.weight(.medium))
            Text(
                "Toque em + para colar um link do Cifra Club ou abrir por URL. "
                    + "Tudo fica salvo localmente."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button("Colar link") {
                    Task { await model.pasteAndOpen() }
                }
                .buttonStyle(.borderedProminent)

                Button("Abrir URL") {
                    model.isOpenURLPresented = true
                }
                .buttonStyle(.bordered)
            }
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
            .padding(.vertical, 12)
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
