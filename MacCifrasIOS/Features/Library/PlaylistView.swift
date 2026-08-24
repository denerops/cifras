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
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { offset, song in
                                SongRow(song: song) {
                                    model.openStoredSong(song)
                                }
                                if offset < songs.count - 1 {
                                    Divider().opacity(0.35).padding(.leading, 12)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .navigationTitle(resolved.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                KeepDisplayAwakeToolbarButton()
            }
        }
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
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
