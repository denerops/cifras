import MacCifrasCore
import SwiftUI

private struct SearchRow: Identifiable {
    enum Content {
        case header(String)
        case artist(StoredArtist)
        case song(LibrarySearchSong)
        case remote(CifraClubSearchHit)
    }

    let id: String
    let content: Content
}

struct SearchView: View {
    @Bindable var model: AppViewModel
    @FocusState private var isFocused: Bool

    private var query: String {
        model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Headers are part of the row list so a shrinking result set never indexes
    /// a stale position. Offset identities were crashing after repeated edits.
    private var rows: [SearchRow] {
        var rows: [SearchRow] = []
        var seen: Set<String> = []

        func append(_ id: String, _ content: SearchRow.Content) {
            guard seen.insert(id).inserted else { return }
            rows.append(SearchRow(id: id, content: content))
        }

        let artists = model.searchResults.artists
        let songs = model.searchResults.songs
        if !artists.isEmpty || !songs.isEmpty {
            append("header-library", .header("Biblioteca"))
        }
        for artist in artists {
            append("artist-\(artist.id)", .artist(artist))
        }
        for song in songs {
            append("song-\(song.id)", .song(song))
        }

        let remote = model.remoteSearchHits
        if !remote.isEmpty {
            append("header-remote", .header("Cifra Club"))
        }
        for hit in remote {
            append("remote-\(hit.id)", .remote(hit))
        }
        return rows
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
                        if rows.isEmpty && !model.isRemoteSearching && !SongLibrary.looksLikeCifraClubURL(query) {
                            Text("Nenhum resultado")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 24)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(rows) { row in
                                    switch row.content {
                                    case .header(let title):
                                        sectionLabel(title)
                                    case .artist(let artist):
                                        let resolved = model.artist(id: artist.id) ?? artist
                                        Button {
                                            model.openArtist(resolved)
                                        } label: {
                                            LibraryMediaRow(
                                                title: resolved.name,
                                                subtitle: "Artista",
                                                imageURL: resolved.imageURL,
                                                imageName: resolved.name
                                            )
                                        }
                                        .buttonStyle(.interactiveRow)
                                        .accessibilityLabel("\(resolved.name), artista")
                                        .task(id: resolved.id) {
                                            await model.ensureArtistArtwork(resolved)
                                        }

                                    case .song(let song):
                                        Button {
                                            model.openSearchSong(song)
                                        } label: {
                                            LibraryMediaRow(
                                                title: song.title,
                                                subtitle: song.artistName,
                                                imageURL: model.artistImageURL(for: song.artistID),
                                                imageName: song.artistName
                                            )
                                        }
                                        .buttonStyle(.interactiveRow)
                                        .accessibilityLabel("\(song.title), \(song.artistName)")
                                        .task(id: song.artistID) {
                                            guard let artist = model.artist(id: song.artistID) else {
                                                return
                                            }
                                            await model.ensureArtistArtwork(artist)
                                        }

                                    case .remote(let hit):
                                        Button {
                                            model.openRemoteSearchHit(hit)
                                        } label: {
                                            LibraryMediaRow(
                                                title: hit.title,
                                                subtitle: hit.kind == .artist ? "Artista · baixar" : hit.artistName,
                                                imageURL: model.searchImageURL(for: hit),
                                                imageName: hit.artistName,
                                                trailingSymbol: "arrow.down.circle"
                                            )
                                        }
                                        .buttonStyle(.interactiveRow)
                                        .accessibilityLabel("\(hit.title), \(hit.artistName), baixar do Cifra Club")
                                        .task(id: hit.id) {
                                            guard model.searchImageURL(for: hit) == nil,
                                                  let slug = CifraClubParser.artistSlug(from: hit.sourceURL)
                                            else { return }
                                            let name = hit.kind == .artist ? hit.title : hit.artistName
                                            await model.ensureSearchArtwork(slug: slug, name: name)
                                        }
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
                    model.noteSearchQueryChanged()
                }
                .submitLabel(.search)
        }
        .padding(.leading, 14)
        .padding(.trailing, 40)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.08))
        }
        .overlay(alignment: .trailing) {
            // Stay mounted while the field is focused. Inserting and removing
            // this button recreates the text field and crashes the keyboard.
            Button {
                model.searchQuery = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.interactiveIcon)
            .opacity(query.isEmpty ? 0 : 1)
            .allowsHitTesting(!query.isEmpty)
            .accessibilityHidden(query.isEmpty)
            .accessibilityLabel("Limpar busca")
            .padding(.trailing, 6)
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

}
