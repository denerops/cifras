import MacCifrasCore
import SwiftUI

struct PlaylistView: View {
    @Bindable var model: AppViewModel
    let playlist: StoredPlaylist

    @State private var songs: [StoredSongSummary] = []

    private var resolved: StoredPlaylist {
        model.playlists.first(where: { $0.id == playlist.id }) ?? playlist
    }

    private var countText: String {
        let count = max(songs.count, resolved.songCount)
        return count == 1 ? "1 música" : "\(count) músicas"
    }

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(resolved.name)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                        Text(countText)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                    .padding(.horizontal, 16)

                    if songs.isEmpty {
                        ContentUnavailableView(
                            "Playlist vazia",
                            systemImage: "music.note.list",
                            description: Text("Abra uma cifra e use o ícone de bookmark para adicionar músicas aqui.")
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                        .padding(.horizontal, 16)
                    } else {
                        LibraryGlassList(items: songs) { song in
                            SongRow(
                                song: song,
                                imageURL: model.artists.first(where: { $0.id == song.artistID })?.imageURL
                            ) {
                                model.openStoredSong(song)
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(resolved.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LibraryAtmosphere.screen, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .task(id: playlist.id) {
            reloadSongs()
        }
        .onChange(of: model.playlists) { _, _ in
            reloadSongs()
        }
    }

    private func reloadSongs() {
        songs = model.songs(for: resolved)
    }
}

struct PlaylistRow: View {
    let playlist: StoredPlaylist
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LibraryMediaRow(
                title: playlist.name,
                subtitle: playlist.songCount == 1 ? "1 música" : "\(playlist.songCount) músicas",
                symbol: "music.note.list"
            )
        }
        .buttonStyle(.plain)
    }
}
