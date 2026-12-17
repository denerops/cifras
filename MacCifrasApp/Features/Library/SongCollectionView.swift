import MacCifrasCore
import SwiftUI

/// Full Recentes or Favoritos list. Home only shows a preview.
struct SongCollectionView: View {
    @Bindable var model: AppViewModel
    let kind: SongCollectionKind

    @State private var listFilter: SongListFilter = .recent
    @State private var isSearchPresented = false
    @State private var listQuery = ""

    private var sourceSongs: [StoredSongSummary] {
        switch kind {
        case .recents: model.recentSongs
        case .favorites: model.favoriteSongs
        }
    }

    private var initials: [String] {
        SongCollectionList.initials(in: sourceSongs)
    }

    private var isSearching: Bool {
        !SearchText.fold(listQuery).isEmpty
    }

    private var favoriteSongs: [StoredSongSummary] {
        if isSearching {
            return SongCollectionList.matching(sourceSongs, query: listQuery)
        }
        return SongCollectionList.apply(listFilter, to: sourceSongs)
    }

    private var recentSections: [SongListSection] {
        SongCollectionList.recentSections(
            SongCollectionList.matching(sourceSongs, query: listQuery)
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if sourceSongs.isEmpty {
                    emptyCollection
                } else {
                    if kind == .favorites {
                        filterBar
                    }

                    if isSearchPresented {
                        listSearchField
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    listContent
                }
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
            .animation(.smooth(duration: 0.18), value: isSearchPresented)
        }
        .scrollContentBackground(.hidden)
        .background {
            LibraryAtmosphere()
                .ignoresSafeArea()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: initials) { _, letters in
            if case .initial(let letter) = listFilter, !letters.contains(letter) {
                listFilter = .recent
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(kind.title)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                Text(SongCollectionList.countText(for: sourceSongs.count))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.62))
            }
            Spacer(minLength: 8)
            if !sourceSongs.isEmpty {
                searchButton
            }
        }
    }

    private var searchButton: some View {
        Button {
            withAnimation(.smooth(duration: 0.18)) {
                isSearchPresented.toggle()
                if !isSearchPresented {
                    listQuery = ""
                }
            }
        } label: {
            Image(systemName: isSearchPresented ? "xmark" : "magnifyingglass")
                .font(.body.weight(.semibold))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .help(isSearchPresented ? "Fechar busca" : "Buscar nesta lista")
        .accessibilityLabel(isSearchPresented ? "Fechar busca" : "Buscar nesta lista")
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterTag(title: "Recentes", isSelected: listFilter == .recent && !isSearching) {
                    selectFilter(.recent)
                }
                ForEach(initials, id: \.self) { letter in
                    filterTag(title: letter, isSelected: listFilter == .initial(letter) && !isSearching) {
                        selectFilter(.initial(letter))
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func selectFilter(_ filter: SongListFilter) {
        listFilter = filter
        if isSearching || isSearchPresented {
            listQuery = ""
            isSearchPresented = false
        }
    }

    private func filterTag(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, title.count > 1 ? 9 : 8)
                .padding(.vertical, 5)
                .foregroundStyle(isSelected ? Color.black.opacity(0.9) : .primary)
                .background {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(AppTheme.accent)
                    } else {
                        Capsule(style: .continuous)
                            .fill(.white.opacity(0.06))
                    }
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(.white.opacity(isSelected ? 0 : 0.08), lineWidth: 1)
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.interactivePill)
    }

    private var listSearchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            LiveTextField(
                text: $listQuery,
                placeholder: "Buscar músicas…",
                autoFocus: true
            )
            .frame(maxWidth: .infinity, minHeight: 20)
            if !listQuery.isEmpty {
                Button {
                    listQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Limpar busca")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var listContent: some View {
        switch kind {
        case .recents:
            if recentSections.isEmpty {
                emptySearch
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(recentSections) { section in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(section.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.white.opacity(0.5))
                                .textCase(.uppercase)
                                .padding(.horizontal, 4)
                            LibraryGlassList(items: section.songs) { song in
                                songRow(song)
                            }
                        }
                    }
                }
            }
        case .favorites:
            if favoriteSongs.isEmpty {
                emptySearch
            } else {
                LibraryGlassList(items: favoriteSongs) { song in
                    songRow(song)
                }
            }
        }
    }

    private func songRow(_ song: StoredSongSummary) -> some View {
        SongRow(
            song: song,
            imageURL: model.artists.first { $0.id == song.artistID }?.imageURL,
            showsCover: true,
            showsKey: false
        ) {
            model.openStoredSong(song)
        }
        .task(id: song.artistID) {
            guard let artist = model.artists.first(where: { $0.id == song.artistID }) else { return }
            await model.ensureArtistArtwork(artist)
        }
    }

    private var emptyCollection: some View {
        ContentUnavailableView(
            "Nenhuma música",
            systemImage: kind == .favorites ? "heart" : "clock",
            description: Text(
                kind == .favorites
                    ? "Marque uma cifra com o coração para ela aparecer aqui."
                    : "Abra uma cifra para ela aparecer aqui."
            )
        )
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var emptySearch: some View {
        ContentUnavailableView(
            "Nenhum resultado",
            systemImage: "magnifyingglass",
            description: Text("Nenhuma música corresponde à busca.")
        )
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}
