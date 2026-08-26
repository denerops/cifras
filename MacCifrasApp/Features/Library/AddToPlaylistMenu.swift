import SwiftUI
import MacCifrasCore

struct AddToPlaylistMenu: View {
    enum Presentation {
        case toolbarIcon
        case labeled
    }

    @Bindable var model: AppViewModel
    var presentation: Presentation = .toolbarIcon
    @State private var isNewPlaylistPresented = false
    @State private var newPlaylistName = ""

    var body: some View {
        Menu {
            if model.playlists.isEmpty {
                Text("Nenhuma playlist ainda")
            }
            ForEach(model.playlists) { playlist in
                Button {
                    model.addCurrentSongToPlaylist(playlist.id)
                } label: {
                    if model.playlistMembership.contains(playlist.id) {
                        Label(playlist.name, systemImage: "checkmark")
                    } else {
                        Text(playlist.name)
                    }
                }
            }
            Divider()
            Button {
                newPlaylistName = ""
                isNewPlaylistPresented = true
            } label: {
                Label("Nova playlist", systemImage: "plus")
            }
        } label: {
            switch presentation {
            case .toolbarIcon:
                Image(systemName: model.isCurrentSongBookmarked ? "bookmark.fill" : "bookmark")
            case .labeled:
                Label(
                    "Adicionar à playlist",
                    systemImage: model.isCurrentSongBookmarked ? "bookmark.fill" : "bookmark"
                )
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            }
        }
        .help("Adicionar à playlist")
        .onAppear {
            model.refreshPlaylistMembership()
        }
        .alert("Nova playlist", isPresented: $isNewPlaylistPresented) {
            TextField("Nome", text: $newPlaylistName)
            Button("Criar") {
                model.createPlaylistAndAddCurrentSong(name: newPlaylistName)
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("A cifra atual será adicionada à playlist.")
        }
    }
}

struct CreatePlaylistButton: View {
    @Bindable var model: AppViewModel
    @State private var isPresented = false
    @State private var name = ""

    var body: some View {
        Button {
            name = ""
            isPresented = true
        } label: {
            Label("Nova playlist", systemImage: "plus")
                .font(.callout.weight(.semibold))
        }
        .buttonStyle(.plain)
        .alert("Nova playlist", isPresented: $isPresented) {
            TextField("Nome", text: $name)
            Button("Criar") {
                model.createPlaylist(name: name)
            }
            Button("Cancelar", role: .cancel) {}
        }
    }
}
