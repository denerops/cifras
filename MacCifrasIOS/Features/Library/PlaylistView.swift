import MacCifrasCore
import SwiftUI

struct PlaylistView: View {
    @Bindable var model: AppViewModel
    let playlist: StoredPlaylist

    @Environment(\.dismiss) private var dismiss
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
        ZStack {
            LibraryAtmosphere()

            VStack(alignment: .leading, spacing: 12) {
                header
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                if songs.isEmpty {
                    ContentUnavailableView(
                        "Playlist vazia",
                        systemImage: "music.note.list",
                        description: Text("Abra uma cifra e use o ícone de bookmark para adicionar músicas aqui.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(songs) { song in
                            SongRow(
                                song: song,
                                imageURL: model.artists.first(where: { $0.id == song.artistID })?.imageURL
                            ) {
                                model.startPerformance(
                                    playlistName: resolved.name,
                                    songs: songs,
                                    startingAt: song
                                )
                            }
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets())
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    model.removeSong(song, fromPlaylist: resolved.id)
                                    songs.removeAll { $0.id == song.id }
                                } label: {
                                    Label("Remover", systemImage: "trash")
                                }
                            }
                        }
                        .onMove { source, destination in
                            songs.move(fromOffsets: source, toOffset: destination)
                            model.reorderPlaylist(playlistID: resolved.id, songs: songs)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .navigationTitle(resolved.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(LibraryAtmosphere.screen, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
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
                .accessibilityLabel("Opções da playlist")
            }
            if songs.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
        }
        .alert("Renomear playlist", isPresented: $isRenamePresented) {
            TextField("Nome", text: $renameText)
            Button("Salvar") { model.renamePlaylist(id: resolved.id, name: renameText) }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Excluir playlist?", isPresented: $isDeletePresented) {
            Button("Excluir", role: .destructive) {
                model.deletePlaylist(id: resolved.id)
                dismiss()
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(resolved.name)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
            Text(countText)
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.62))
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
        .buttonStyle(.interactiveRow)
    }
}
