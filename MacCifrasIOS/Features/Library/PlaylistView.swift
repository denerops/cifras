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

            List {
                header
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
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
                            imageURL: model.artists.first(where: { $0.id == song.artistID })?.imageURL,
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
                        .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8))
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
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .background {
            NavigationPopGestureEnabler()
                .frame(width: 0, height: 0)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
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
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(resolved.name)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                Text(countText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.62))
            }
            Spacer(minLength: 8)
            if songs.count > 1 {
                EditButton()
            }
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
                    .font(.title3)
            }
            .accessibilityLabel("Opções da playlist")
        }
    }

    private func reloadSongs() {
        songs = model.songs(for: resolved)
    }
}
