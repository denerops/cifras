import SwiftUI
import MacCifrasCore

private enum SpotlightItem: Hashable {
    case song(LibrarySearchSong)
    case artist(StoredArtist)
    case remote(CifraClubSearchHit)
    case openURL(String)
}

struct SpotlightSearchView: View {
    @Bindable var model: AppViewModel
    @State private var selectedIndex: Int = 0
    /// Local snapshot so AppKit keystroke callbacks always force a SwiftUI redraw.
    @State private var displayedQuery: String = ""
    @State private var displayedResults = LibrarySearchResults(artists: [], songs: [])
    @State private var resultsEpoch: Int = 0

    private var query: String {
        displayedQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var items: [SpotlightItem] {
        var result: [SpotlightItem] = []
        if SongLibrary.looksLikeCifraClubURL(query) {
            result.append(.openURL(query))
        }
        result += displayedResults.artists.map(SpotlightItem.artist)
        result += displayedResults.songs.map(SpotlightItem.song)
        result += model.remoteSearchHits.map(SpotlightItem.remote)
        return result
    }

    private var showsResultsPanel: Bool {
        !query.isEmpty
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

                if showsResultsPanel {
                    Divider().opacity(0.35)
                    resultsList
                        .id(resultsEpoch)
                }
            }
            .frame(width: 560, alignment: .top)
            // Glass on a background layer so growing results aren't clipped by the effect.
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 36, y: 16)
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .transition(.opacity)
        .onAppear {
            syncDisplayedResults()
        }
        .onChange(of: model.remoteSearchHits) { _, _ in
            resultsEpoch &+= 1
        }
        .onChange(of: model.isRemoteSearching) { _, _ in
            resultsEpoch &+= 1
        }
        .onExitCommand {
            model.closeSearch()
        }
    }

    private var searchField: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.secondary)

            LiveTextField(
                text: $model.searchQuery,
                placeholder: "Buscar músicas e artistas",
                font: .systemFont(ofSize: 17, weight: .regular),
                autoFocus: true,
                onSubmit: activateSelection,
                onTextChange: syncDisplayedResults
            )
            .frame(maxWidth: .infinity, minHeight: 24)

            if !displayedQuery.isEmpty {
                Button {
                    model.searchQuery = ""
                    syncDisplayedResults()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var resultsList: some View {
        if items.isEmpty && !model.isRemoteSearching {
            Text("Nenhum resultado para “\(displayedQuery)”")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            switch item {
                            case .openURL(let url):
                                if index == 0 || !isOpenURL(items[index - 1]) {
                                    sectionLabel("Link")
                                }
                                resultRow(
                                    index: index,
                                    title: "Abrir este link",
                                    subtitle: url,
                                    systemIcon: "link"
                                ) {
                                    selectOpenURL(url)
                                }
                                .id(index)

                            case .artist(let artist):
                                if index == 0 || !isArtist(items[index - 1]) {
                                    sectionLabel("Artistas")
                                }
                                let count = artist.listCount
                                resultRow(
                                    index: index,
                                    title: artist.name,
                                    subtitle: count == 1 ? "1 música" : "\(count) músicas",
                                    artist: artist
                                ) {
                                    selectArtist(artist)
                                }
                                .id(index)
                                .task(id: artist.id) {
                                    await model.ensureArtistArtwork(artist)
                                }

                            case .song(let song):
                                if index == 0 || !isSong(items[index - 1]) {
                                    sectionLabel("Biblioteca")
                                }
                                resultRow(
                                    index: index,
                                    title: song.title,
                                    subtitle: song.artistName,
                                    systemIcon: "music.note"
                                ) {
                                    selectSong(song)
                                }
                                .id(index)

                            case .remote(let hit):
                                if index == 0 || !isRemote(items[index - 1]) {
                                    sectionLabel("Cifra Club")
                                }
                                resultRow(
                                    index: index,
                                    title: hit.title,
                                    subtitle: hit.kind == .artist ? "Artista · baixar" : hit.artistName,
                                    systemIcon: hit.kind == .artist ? "person.fill" : "arrow.down.circle"
                                ) {
                                    selectRemote(hit)
                                }
                                .id(index)
                            }
                        }

                        if model.isRemoteSearching {
                            ProgressView()
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: min(CGFloat(max(items.count, 1)) * 54 + 40, 360))
                .onChange(of: selectedIndex) { _, newValue in
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
            .onKeyPress(.upArrow) {
                moveSelection(by: -1)
                return .handled
            }
            .onKeyPress(.downArrow) {
                moveSelection(by: 1)
                return .handled
            }
        }
    }

    private func isOpenURL(_ item: SpotlightItem) -> Bool {
        if case .openURL = item { return true }
        return false
    }

    private func isArtist(_ item: SpotlightItem) -> Bool {
        if case .artist = item { return true }
        return false
    }

    private func isSong(_ item: SpotlightItem) -> Bool {
        if case .song = item { return true }
        return false
    }

    private func isRemote(_ item: SpotlightItem) -> Bool {
        if case .remote = item { return true }
        return false
    }

    private func syncDisplayedResults() {
        model.updateSearch()
        displayedQuery = model.searchQuery
        displayedResults = model.searchResults
        selectedIndex = 0
        resultsEpoch &+= 1
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 2)
    }

    private func resultRow(
        index: Int,
        title: String,
        subtitle: String,
        systemIcon: String? = nil,
        artist: StoredArtist? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let artist {
                    let resolved = model.artists.first(where: { $0.id == artist.id }) ?? artist
                    ArtistAvatar(name: resolved.name, imageURL: resolved.imageURL, size: 32)
                } else if let systemIcon {
                    Image(systemName: systemIcon)
                        .frame(width: 22)
                        .foregroundStyle(selectedIndex == index ? Color.white.opacity(0.95) : .secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(selectedIndex == index ? .white : .primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(selectedIndex == index ? Color.white.opacity(0.8) : .secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selectedIndex == index ? Color.accentColor.opacity(0.85) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                selectedIndex = index
            }
        }
    }

    private func moveSelection(by delta: Int) {
        guard !items.isEmpty else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), items.count - 1)
    }

    private func activateSelection() {
        // Ensure Enter uses the latest query even if a keystroke callback was coalesced.
        syncDisplayedResults()
        if items.isEmpty, SongLibrary.looksLikeCifraClubURL(query) {
            selectOpenURL(query)
            return
        }
        guard items.indices.contains(selectedIndex) else { return }
        switch items[selectedIndex] {
        case .artist(let artist):
            selectArtist(artist)
        case .song(let song):
            selectSong(song)
        case .remote(let hit):
            selectRemote(hit)
        case .openURL(let url):
            selectOpenURL(url)
        }
    }

    private func selectArtist(_ artist: StoredArtist) {
        model.closeSearch()
        model.openArtist(artist)
    }

    private func selectSong(_ song: LibrarySearchSong) {
        model.closeSearch()
        model.openSearchSong(song)
    }

    private func selectRemote(_ hit: CifraClubSearchHit) {
        model.openRemoteSearchHit(hit)
    }

    private func selectOpenURL(_ url: String) {
        model.closeSearch()
        Task { await model.load(from: url) }
    }
}
