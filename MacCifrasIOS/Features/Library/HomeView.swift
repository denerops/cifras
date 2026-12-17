import MacCifrasCore
import SwiftUI

struct HomeView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    homeHeader

                    if model.isLibraryLoading {
                        ProgressView()
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                    } else if model.recentSongs.isEmpty && model.artists.isEmpty && model.favoriteSongs.isEmpty {
                        emptyLibrary
                    } else {
                        let favorites = model.favoriteSongs
                        if !favorites.isEmpty {
                            section(title: "Favoritos") {
                                LibraryGlassList(items: Array(favorites.prefix(8))) { song in
                                    SongRow(song: song, showsCover: false) {
                                        model.openStoredSong(song)
                                    }
                                }
                            }
                        }

                        if !model.recentSongs.isEmpty {
                            section(title: "Recentes") {
                                LibraryGlassList(items: Array(model.recentSongs.prefix(10))) { song in
                                    SongRow(song: song, showsCover: false) {
                                        model.openStoredSong(song)
                                    }
                                }
                            }
                        }

                        if !model.recentArtists.isEmpty {
                            section(title: "Artistas") {
                                LibraryGlassList(items: Array(model.recentArtists.prefix(10))) { artist in
                                    ArtistRow(model: model, artist: artist) {
                                        model.openArtist(artist)
                                    }
                                }
                            }
                        }
                    }

                    if !model.isLibraryLoading {
                        section(title: "Playlists") {
                            VStack(alignment: .leading, spacing: 10) {
                                if model.playlists.isEmpty {
                                    ContentUnavailableView(
                                        "Nenhuma playlist",
                                        systemImage: "music.note.list",
                                        description: Text("Crie playlists para organizar suas cifras favoritas.")
                                    )
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 28)
                                    .padding(.horizontal, 16)
                                } else {
                                    LibraryGlassList(items: model.playlists) { playlist in
                                        PlaylistRow(playlist: playlist) {
                                            model.openPlaylist(playlist)
                                        }
                                    }
                                }
                                HStack {
                                    CreatePlaylistButton(model: model)
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var homeHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Home")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
            if !model.activeArtistDownloads.isEmpty {
                ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var emptyLibrary: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Nenhuma cifra salva ainda")
                .font(.title3.weight(.medium))
            Text("No Safari, compartilhe uma página do Cifra Club com o Cifras — ou cole o link na aba Buscar.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Abrir Buscar") {
                model.selectedTab = .search
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 40)
    }

    @ViewBuilder
    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
            content()
        }
    }
}

struct SongRow: View {
    let song: StoredSongSummary
    var imageURL: URL? = nil
    var showsCover: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LibraryMediaRow(
                title: song.title,
                subtitle: song.artistName,
                imageURL: imageURL,
                imageName: song.artistName,
                trailingText: song.key,
                showsCover: showsCover
            )
        }
        .buttonStyle(.interactiveRow)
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
            LibraryMediaRow(
                title: resolved.name,
                subtitle: resolved.listCount == 1 ? "1 música" : "\(resolved.listCount) músicas",
                imageURL: resolved.imageURL,
                imageName: resolved.name
            )
        }
        .buttonStyle(.interactiveRow)
        .task(id: artist.id) {
            await model.ensureArtistArtwork(artist)
        }
    }
}
