import SwiftUI
import MacCifrasCore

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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(resolved.name)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                    Text(countText)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.62))
                }

                if songs.isEmpty {
                    ContentUnavailableView(
                        "Playlist vazia",
                        systemImage: "music.note.list",
                        description: Text("Abra uma cifra e use o ícone de bookmark para adicionar músicas aqui.")
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .libraryGlassCard(cornerRadius: 18)
                } else {
                    LibraryGlassList(items: songs) { song in
                        SongRow(song: song) {
                            model.openStoredSong(song)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .background(LibraryAtmosphere())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            HStack(spacing: 12) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text(playlist.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(
                        playlist.songCount == 1
                            ? "1 música"
                            : "\(playlist.songCount) músicas"
                    )
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
