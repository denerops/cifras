import MacCifrasCore
import SwiftUI

private enum SearchItem: Hashable {
    case song(LibrarySearchSong)
    case artist(StoredArtist)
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
    }

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    searchField
                        .padding(.horizontal, 16)
                        .padding(.top, 4)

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
                        .buttonStyle(.plain)
                    }

                    if !query.isEmpty {
                        if items.isEmpty && !SongLibrary.looksLikeCifraClubURL(query) {
                            Text("Nenhum resultado")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 24)
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                                    switch item {
                                    case .artist(let artist):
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
                                        .buttonStyle(.plain)

                                    case .song(let song):
                                        Button {
                                            model.openSearchSong(song)
                                        } label: {
                                            LibraryMediaRow(
                                                title: song.title,
                                                subtitle: song.artistName,
                                                imageName: song.artistName
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Buscar")
        .navigationBarTitleDisplayMode(.large)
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
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.08))
        }
    }
}
