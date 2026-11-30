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
                VStack(alignment: .leading, spacing: 4) {
                    Text(resolved.name)
                        .font(.largeTitle.weight(.semibold))
                    Text(countText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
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
                    .font(.title3)
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 40, height: 40)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.white.opacity(0.06))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(
                        playlist.songCount == 1
                            ? "1 música"
                            : "\(playlist.songCount) músicas"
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
    }
}
