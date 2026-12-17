import MacCifrasCore
import SwiftUI

private enum SearchItem: Hashable {
    case song(LibrarySearchSong)
    case artist(StoredArtist)
    case remote(CifraClubSearchHit)
}

struct SearchView: View {
    @Bindable var model: AppViewModel
    @FocusState private var isFocused: Bool

    private var query: String {
        model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var items: [SearchItem] {
        model.searchResults.artists.map(SearchItem.artist)
            + model.searchResults.songs.map(SearchItem.song)
            + model.remoteSearchHits.map(SearchItem.remote)
    }

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Buscar")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                    searchField
                        .padding(.horizontal, 16)

                    if SongLibrary.looksLikeCifraClubURL(query) {
                        Button {
                            Task { await model.load(from: query) }
                        } label: {
                            Label("Abrir este link", systemImage: "link")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.interactiveRow)
                        .accessibilityLabel("Abrir link do Cifra Club")
                    }

                    if !query.isEmpty {
                        if items.isEmpty && !model.isRemoteSearching && !SongLibrary.looksLikeCifraClubURL(query) {
                            Text("Nenhum resultado")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 24)
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                                    switch item {
                                    case .artist(let artist):
                                        if index == 0 || !isArtist(items[index - 1]) {
                                            sectionLabel("Biblioteca")
                                        }
                                        Button {
                                            model.openArtist(artist)
                                        } label: {
                                            LibraryMediaRow(
                                                title: artist.name,
                                                subtitle: "Artista",
                                                imageURL: artist.imageURL,
                                                imageName: artist.name
                                            )
                                        }
                                        .buttonStyle(.interactiveRow)
                                        .accessibilityLabel("\(artist.name), artista")

                                    case .song(let song):
                                        if index == 0 || (!isSong(items[index - 1]) && !isArtist(items[index - 1])) {
                                            sectionLabel("Biblioteca")
                                        }
                                        Button {
                                            model.openSearchSong(song)
                                        } label: {
                                            LibraryMediaRow(
                                                title: song.title,
                                                subtitle: song.artistName,
                                                imageName: song.artistName
                                            )
                                        }
                                        .buttonStyle(.interactiveRow)
                                        .accessibilityLabel("\(song.title), \(song.artistName)")

                                    case .remote(let hit):
                                        if index == 0 || !isRemote(items[index - 1]) {
                                            sectionLabel("Cifra Club")
                                        }
                                        Button {
                                            model.openRemoteSearchHit(hit)
                                        } label: {
                                            LibraryMediaRow(
                                                title: hit.title,
                                                subtitle: hit.kind == .artist ? "Artista · baixar" : hit.artistName,
                                                imageURL: hit.imageURL,
                                                imageName: hit.artistName,
                                                trailingSymbol: "arrow.down.circle"
                                            )
                                        }
                                        .buttonStyle(.interactiveRow)
                                        .accessibilityLabel("\(hit.title), \(hit.artistName), baixar do Cifra Club")
                                    }
                                }

                                if model.isRemoteSearching {
                                    ProgressView()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 16)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollContentBackground(.hidden)
        }
        .background {
            NavigationPopGestureEnabler()
                .frame(width: 0, height: 0)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            isFocused = true
            model.updateSearch()
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Músicas, artistas ou link", text: $model.searchQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($isFocused)
                .onChange(of: model.searchQuery) { _, _ in
                    model.updateSearch()
                }
                .submitLabel(.search)

            if !query.isEmpty {
                Button {
                    model.searchQuery = ""
                    model.updateSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.interactiveIcon)
                .accessibilityLabel("Limpar busca")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.08))
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)
    }

    private func isArtist(_ item: SearchItem) -> Bool {
        if case .artist = item { return true }
        return false
    }

    private func isSong(_ item: SearchItem) -> Bool {
        if case .song = item { return true }
        return false
    }

    private func isRemote(_ item: SearchItem) -> Bool {
        if case .remote = item { return true }
        return false
    }
}
