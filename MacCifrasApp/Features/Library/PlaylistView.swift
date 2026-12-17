import SwiftUI
import MacCifrasCore

struct PlaylistView: View {
    @Bindable var model: AppViewModel
    let playlist: StoredPlaylist

    @State private var songs: [StoredSongSummary] = []
    @State private var isRenamePresented = false
    @State private var renameText = ""
    @State private var isDeletePresented = false

    private var resolved: StoredPlaylist {
        model.playlists.first(where: { $0.id == playlist.id }) ?? playlist
    }

    private var countText: String {
        let count = max(songs.count, resolved.songCount)
        return count == 1 ? "1 música" : "\(count) músicas"
    }

    var body: some View {
        List {
            playlistHeader
                .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            if songs.isEmpty {
                ContentUnavailableView(
                    "Playlist vazia",
                    systemImage: "music.note.list",
                    description: Text("Abra uma cifra e use o ícone de bookmark para adicionar músicas aqui.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                ForEach(songs) { song in
                    SongRow(
                        song: song,
                        imageURL: model.artists.first { $0.id == song.artistID }?.imageURL,
                        showsCover: true,
                        showsKey: false
                    ) {
                        model.startPerformance(
                            playlistName: resolved.name,
                            songs: songs,
                            startingAt: song
                        )
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .contextMenu {
                        Button(role: .destructive) {
                            model.removeSong(song, fromPlaylist: resolved.id)
                            songs.removeAll { $0.id == song.id }
                        } label: { Label("Remover da playlist", systemImage: "trash") }
                    }
                }
                .onMove { source, destination in
                    songs.move(fromOffsets: source, toOffset: destination)
                    model.reorderPlaylist(playlistID: resolved.id, songs: songs)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 24)
        .frame(maxWidth: 820, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LibraryAtmosphere())
        .alert("Renomear playlist", isPresented: $isRenamePresented) {
            TextField("Nome", text: $renameText)
            Button("Salvar") { model.renamePlaylist(id: resolved.id, name: renameText) }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Excluir playlist?", isPresented: $isDeletePresented) {
            Button("Excluir", role: .destructive) {
                model.deletePlaylist(id: resolved.id)
                model.goHome()
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("As cifras continuam salvas na biblioteca.")
        }
        .task(id: playlist.id) {
            reloadSongs()
        }
        .onChange(of: model.playlists) { _, _ in
            reloadSongs()
        }
    }

    private var playlistHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(resolved.name)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                Text(countText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.62))
            }
            Spacer()
            Menu {
                Button {
                    renameText = resolved.name
                    isRenamePresented = true
                } label: { Label("Renomear", systemImage: "pencil") }
                Button(role: .destructive) {
                    isDeletePresented = true
                } label: { Label("Excluir playlist", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Opções da playlist")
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
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.interactiveRow)
    }
}
