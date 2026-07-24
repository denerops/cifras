import MacCifrasCore
import SwiftUI

private enum SearchItem: Hashable {
    case song(LibrarySearchSong)
    case artist(StoredArtist)
}

struct SearchSheetView: View {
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
        ZStack(alignment: .top) {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture {
                    model.closeSearch()
                }

            VStack(spacing: 0) {
                searchField

                if !query.isEmpty {
                    Divider().opacity(0.35)
                    resultsList
                }
            }
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, 56)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            isFocused = true
            model.updateSearch()
        }
    }

    private var searchField: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(.secondary)

            TextField("Buscar músicas e artistas", text: $model.searchQuery)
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

            Button("Cancelar") {
                model.closeSearch()
            }
            .font(.body.weight(.medium))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var resultsList: some View {
        if items.isEmpty {
            Text("Nenhum resultado")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        switch item {
                        case .artist(let artist):
                            Button {
                                model.closeSearch()
                                model.openArtist(artist)
                            } label: {
                                HStack(spacing: 12) {
                                    ArtistAvatar(name: artist.name, imageURL: artist.imageURL, size: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(artist.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text("Artista")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                        case .song(let song):
                            Button {
                                model.closeSearch()
                                model.openSearchSong(song)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "music.note")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(song.title)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(song.artistName)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxHeight: 360)
        }
    }
}
