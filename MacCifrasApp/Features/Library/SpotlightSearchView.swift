import SwiftUI
import MacCifrasCore

private enum SpotlightItem: Hashable {
    case song(StoredSongSummary)
    case artist(StoredArtist)
}

struct SpotlightSearchView: View {
    @Bindable var model: AppViewModel
    @FocusState private var isSearchFocused: Bool
    @State private var selectedIndex: Int = 0

    private var query: String {
        model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var items: [SpotlightItem] {
        // Artists first — searching a name should surface the artist, then their songs.
        model.searchResults.artists.map(SpotlightItem.artist)
            + model.searchResults.songs.map(SpotlightItem.song)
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
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(width: 560, alignment: .top)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
            .shadow(color: .black.opacity(0.25), radius: 36, y: 16)
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.smooth(duration: 0.16), value: showsResultsPanel)
        }
        .transition(.opacity)
        .onAppear {
            isSearchFocused = true
            selectedIndex = 0
            model.updateSearch()
        }
        .onChange(of: model.searchQuery) { _, _ in
            selectedIndex = 0
            model.updateSearch()
        }
        .onChange(of: items.count) { _, _ in
            if selectedIndex >= items.count {
                selectedIndex = max(0, items.count - 1)
            }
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

            TextField("Buscar músicas e artistas", text: $model.searchQuery)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($isSearchFocused)
                .onSubmit {
                    activateSelection()
                }

            if !model.searchQuery.isEmpty {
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
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var resultsList: some View {
        if items.isEmpty {
            Text("Nenhum resultado para “\(model.searchQuery)”")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if !model.searchResults.artists.isEmpty {
                            sectionLabel("Artistas")
                            ForEach(Array(model.searchResults.artists.enumerated()), id: \.element.id) { offset, artist in
                                resultRow(
                                    index: offset,
                                    title: artist.name,
                                    subtitle: artist.songCount == 1 ? "1 música" : "\(artist.songCount) músicas",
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

                        if !model.searchResults.songs.isEmpty {
                            sectionLabel("Músicas")
                            ForEach(Array(model.searchResults.songs.enumerated()), id: \.element.id) { offset, song in
                                let index = model.searchResults.artists.count + offset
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
                .frame(maxHeight: min(CGFloat(items.count) * 54 + 40, 320))
                .onChange(of: selectedIndex) { _, newValue in
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
            .focusable()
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

    private func selectSong(_ song: StoredSongSummary) {
        model.closeSearch()
        model.openStoredSong(song)
    }
}
