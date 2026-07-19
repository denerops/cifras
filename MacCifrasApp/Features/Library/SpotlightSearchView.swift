import SwiftUI
import MacCifrasCore

private enum SpotlightItem: Hashable {
    case song(LibrarySearchSong)
    case artist(StoredArtist)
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
        displayedResults.artists.map(SpotlightItem.artist)
            + displayedResults.songs.map(SpotlightItem.song)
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
        if items.isEmpty {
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
                        if !displayedResults.artists.isEmpty {
                            sectionLabel("Artistas")
                            ForEach(Array(displayedResults.artists.enumerated()), id: \.element.id) { offset, artist in
                                let count = artist.listCount
                                resultRow(
                                    index: offset,
                                    title: artist.name,
                                    subtitle: count == 1 ? "1 música" : "\(count) músicas",
                                    artist: artist
                                ) {
                                    selectArtist(artist)
                                }
                                .id(offset)
                                .task(id: artist.id) {
                                    await model.ensureArtistArtwork(artist)
                                }
                            }
                        }

                        if !displayedResults.songs.isEmpty {
                            sectionLabel("Músicas")
                            ForEach(Array(displayedResults.songs.enumerated()), id: \.element.id) { offset, song in
                                let index = displayedResults.artists.count + offset
                                resultRow(
                                    index: index,
                                    title: song.title,
                                    subtitle: song.artistName,
                                    systemIcon: "music.note"
                                ) {
                                    selectSong(song)
                                }
                                .id(index)
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: min(CGFloat(max(items.count, 1)) * 54 + 40, 320))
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
        guard items.indices.contains(selectedIndex) else { return }
        switch items[selectedIndex] {
        case .artist(let artist):
            selectArtist(artist)
        case .song(let song):
            selectSong(song)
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
}
