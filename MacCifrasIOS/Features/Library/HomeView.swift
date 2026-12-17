import MacCifrasCore
import SwiftUI

struct HomeView: View {
    @Bindable var model: AppViewModel
    @State private var selectedArtistInitial: String?

    private let wideBreakpoint: CGFloat = 700
    private let contentMaxWidth: CGFloat = 980
    private let horizontalPadding: CGFloat = 16
    private let sectionHeaderHeight: CGFloat = 30

    private var availableArtistInitials: [String] {
        var letters = Set<Character>()
        for artist in model.artists {
            if let letter = SearchText.initialLetter(for: artist.name) {
                letters.insert(letter)
            }
        }
        return letters.sorted().map(String.init)
    }

    private var filteredArtists: [StoredArtist] {
        guard let selectedArtistInitial else { return model.recentArtists }
        return model.artists.filter {
            SearchText.initialLetter(for: $0.name).map(String.init) == selectedArtistInitial
        }
    }

    private var continueSong: StoredSongSummary? {
        model.recentSongs.first
    }

    private var isLibraryEmpty: Bool {
        model.recentSongs.isEmpty && model.artists.isEmpty && model.favoriteSongs.isEmpty
    }

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            GeometryReader { geo in
                let isWide = geo.size.width >= wideBreakpoint
                let contentWidth = min(geo.size.width, contentMaxWidth)
                let innerWidth = max(0, contentWidth - horizontalPadding * 2)

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        homeHeader

                        if model.isLibraryLoading {
                            ProgressView()
                                .controlSize(.large)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                        } else if isLibraryEmpty {
                            emptyLibrary
                            playlistsSection(availableWidth: innerWidth)
                        } else {
                            if let song = continueSong {
                                continueBanner(song)
                            }

                            favoritesSection(availableWidth: innerWidth)

                            if isWide {
                                HStack(alignment: .top, spacing: 28) {
                                    recentSongsSection
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    artistsSection
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            } else {
                                recentSongsSection
                                artistsSection
                            }

                            playlistsSection(availableWidth: innerWidth)
                        }
                    }
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    .frame(maxWidth: contentMaxWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: availableArtistInitials) { _, letters in
            if let selectedArtistInitial, !letters.contains(selectedArtistInitial) {
                self.selectedArtistInitial = nil
            }
        }
    }

    // MARK: - Header

    private var homeHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Home")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
            Button {
                model.openSearch()
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.interactiveIcon)
            .accessibilityLabel("Buscar")
            if !model.activeArtistDownloads.isEmpty {
                ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
            }
        }
    }

    // MARK: - Favorites

    @ViewBuilder
    private func favoritesSection(availableWidth: CGFloat) -> some View {
        let favorites = model.favoriteSongs
        if !favorites.isEmpty {
            let columnCount = favoriteColumnCount(for: availableWidth)
            let spacing: CGFloat = 12
            let cardWidth = (availableWidth - spacing * CGFloat(columnCount - 1)) / CGFloat(columnCount)
            let rowCount = columnCount == 1 ? 4 : 2
            let items = Array(favorites.prefix(columnCount * rowCount))
            let rows = stride(from: 0, to: items.count, by: columnCount).map { start in
                Array(items[start..<min(start + columnCount, items.count)])
            }

            VStack(alignment: .leading, spacing: 8) {
                collectionSectionHeader("Favoritos", kind: .favorites)
                VStack(alignment: .leading, spacing: spacing) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(alignment: .top, spacing: spacing) {
                            ForEach(row) { song in
                                FavoriteSongCard(
                                    song: song,
                                    imageURL: artistImageURL(for: song)
                                ) {
                                    model.openStoredSong(song)
                                }
                                .frame(width: cardWidth, alignment: .leading)
                                .task(id: song.artistID) {
                                    await ensureArtwork(for: song)
                                }
                            }
                            if row.count < columnCount {
                                ForEach(0..<(columnCount - row.count), id: \.self) { _ in
                                    Color.clear.frame(width: cardWidth)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Phone stays one column of horizontal cards. iPad picks up the Mac grid.
    private func favoriteColumnCount(for width: CGFloat) -> Int {
        switch width {
        case ..<700: return 1
        case ..<1000: return 2
        default: return 3
        }
    }

    // MARK: - Recents / artists

    @ViewBuilder
    private var recentSongsSection: some View {
        if !model.recentSongs.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                collectionSectionHeader("Recentes", kind: .recents)

                LibraryGlassList(items: Array(model.recentSongs.prefix(10))) { song in
                    SongRow(
                        song: song,
                        imageURL: artistImageURL(for: song),
                        showsCover: true,
                        showsKey: false
                    ) {
                        model.openStoredSong(song)
                    }
                    .task(id: song.artistID) {
                        await ensureArtwork(for: song)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var artistsSection: some View {
        if !model.artists.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    Text("Artistas")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .fixedSize()

                    artistLetterFilterBar
                        .frame(maxHeight: sectionHeaderHeight)
                }
                .frame(maxWidth: .infinity, minHeight: sectionHeaderHeight, maxHeight: sectionHeaderHeight, alignment: .leading)

                let visibleArtists = Array(filteredArtists.prefix(10))
                if visibleArtists.isEmpty {
                    Text(
                        selectedArtistInitial == nil
                            ? "Abra uma cifra para ver artistas recentes aqui."
                            : "Nenhum artista começa com essa letra."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
                } else {
                    LibraryGlassList(items: visibleArtists) { artist in
                        ArtistRow(model: model, artist: artist) {
                            model.openArtist(artist)
                        }
                    }
                    .transaction { transaction in
                        transaction.animation = nil
                    }
                }
            }
        }
    }

    // MARK: - Continue

    private func continueBanner(_ song: StoredSongSummary) -> some View {
        Button {
            model.openStoredSong(song)
        } label: {
            HStack(spacing: 16) {
                ArtistAvatar(
                    name: song.artistName,
                    imageURL: artistImageURL(for: song),
                    size: 64
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text("Continuar")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                        .textCase(.uppercase)
                    Text(song.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(song.artistName)
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                }

                Spacer(minLength: 12)

                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
            .padding(16)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.interactiveCard(cornerRadius: 16))
        .accessibilityLabel("Continuar \(song.title), \(song.artistName)")
        .task(id: song.artistID) {
            await ensureArtwork(for: song)
        }
    }

    // MARK: - Playlists

    private func playlistsSection(availableWidth: CGFloat) -> some View {
        let columnCount = availableWidth < 340 ? 1 : 2
        return section(title: "Playlists") {
            if model.playlists.isEmpty {
                HStack(spacing: 12) {
                    CreatePlaylistChip(model: model)
                        .frame(maxWidth: 220)
                    Text("Organize cifras para o show")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
            } else {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(minimum: 140), spacing: 10),
                        count: columnCount
                    ),
                    alignment: .leading,
                    spacing: 10
                ) {
                    ForEach(model.playlists) { playlist in
                        PlaylistChip(playlist: playlist) {
                            model.openPlaylist(playlist)
                        }
                    }
                    CreatePlaylistChip(model: model)
                }
            }
        }
    }

    // MARK: - Filter / empty

    private var artistLetterFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                artistFilterTag(title: "Recentes", isSelected: selectedArtistInitial == nil) {
                    selectedArtistInitial = nil
                }
                ForEach(availableArtistInitials, id: \.self) { letter in
                    artistFilterTag(title: letter, isSelected: selectedArtistInitial == letter) {
                        selectedArtistInitial = letter
                    }
                }
            }
        }
    }

    private func artistFilterTag(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, title.count > 1 ? 10 : 8)
                .padding(.vertical, 6)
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

    private var emptyLibrary: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Nenhuma cifra salva ainda")
                .font(.title3.weight(.medium))
            Text("No Safari, compartilhe uma página do Cifra Club com o Cifras — ou busque pelo ícone de lupa.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Abrir Buscar") {
                model.openSearch()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.04))
        }
    }

    private func collectionSectionHeader(_ title: String, kind: SongCollectionKind) -> some View {
        Button {
            model.openCollection(kind)
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.interactiveRow)
        .frame(maxWidth: .infinity, minHeight: sectionHeaderHeight, maxHeight: sectionHeaderHeight, alignment: .leading)
        .accessibilityLabel("Abrir \(title)")
    }

    @ViewBuilder
    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
            content()
        }
    }

    private func artistImageURL(for song: StoredSongSummary) -> URL? {
        model.artists.first(where: { $0.id == song.artistID })?.imageURL
    }

    private func ensureArtwork(for song: StoredSongSummary) async {
        guard let artist = model.artists.first(where: { $0.id == song.artistID }) else { return }
        await model.ensureArtistArtwork(artist)
    }
}

// MARK: - Favorite cards

/// Compact horizontal card — same language as Continuar, smaller.
private struct FavoriteSongCard: View {
    let song: StoredSongSummary
    var imageURL: URL? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ArtistAvatar(
                    name: song.artistName,
                    imageURL: imageURL,
                    size: 44
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(song.artistName)
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: "heart.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.accent.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.interactiveCard(cornerRadius: 14))
        .accessibilityLabel(
            song.key.isEmpty
                ? "\(song.title), \(song.artistName)"
                : "\(song.title), \(song.artistName), tom \(song.key)"
        )
    }
}

// MARK: - Rows

/// Shared metrics so Recentes / Artistas rows line up when the home is wide.
private enum LibraryHomeRowMetrics {
    static let avatarSize: CGFloat = 44
    static let horizontalPadding: CGFloat = 4
    static let verticalPadding: CGFloat = 8
    static var rowMinHeight: CGFloat { avatarSize + verticalPadding * 2 }
}

struct SongRow: View {
    let song: StoredSongSummary
    var imageURL: URL? = nil
    var showsCover: Bool = false
    var showsKey: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if showsCover {
                    ArtistAvatar(
                        name: song.artistName,
                        imageURL: imageURL,
                        size: LibraryHomeRowMetrics.avatarSize
                    )
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(song.artistName)
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                if showsKey, !song.key.isEmpty {
                    Text(song.key)
                        .font(.subheadline.weight(.medium).monospaced())
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
            .padding(
                .horizontal,
                showsCover ? LibraryHomeRowMetrics.horizontalPadding : 12
            )
            .padding(.vertical, LibraryHomeRowMetrics.verticalPadding)
            .frame(minHeight: LibraryHomeRowMetrics.rowMinHeight, alignment: .center)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.interactiveRow)
        .accessibilityLabel(
            song.key.isEmpty
                ? "\(song.title), \(song.artistName)"
                : "\(song.title), \(song.artistName), tom \(song.key)"
        )
    }
}

struct ArtistRow: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist
    let action: () -> Void

    private var resolved: StoredArtist {
        model.artists.first(where: { $0.id == artist.id }) ?? artist
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ArtistAvatar(
                    name: resolved.name,
                    imageURL: resolved.imageURL,
                    size: LibraryHomeRowMetrics.avatarSize
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(resolved.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(
                        resolved.listCount == 1
                            ? "1 música"
                            : "\(resolved.listCount) músicas"
                    )
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.62))
                    .lineLimit(1)
                }
                Spacer(minLength: 12)
            }
            .padding(.horizontal, LibraryHomeRowMetrics.horizontalPadding)
            .padding(.vertical, LibraryHomeRowMetrics.verticalPadding)
            .frame(minHeight: LibraryHomeRowMetrics.rowMinHeight, alignment: .center)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.interactiveRow)
        .accessibilityLabel(
            "\(resolved.name), \(resolved.listCount == 1 ? "1 música" : "\(resolved.listCount) músicas")"
        )
        .task(id: artist.id) {
            await model.ensureArtistArtwork(artist)
        }
    }
}

// MARK: - Playlist chips

private struct PlaylistChip: View {
    let playlist: StoredPlaylist
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 32, height: 32)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.accent.opacity(0.16))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(
                        playlist.songCount == 1
                            ? "1 música"
                            : "\(playlist.songCount) músicas"
                    )
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.55))
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.interactiveCard(cornerRadius: 12))
        .accessibilityLabel(
            "\(playlist.name), \(playlist.songCount == 1 ? "1 música" : "\(playlist.songCount) músicas")"
        )
    }
}

private struct CreatePlaylistChip: View {
    @Bindable var model: AppViewModel
    @State private var isPresented = false
    @State private var name = ""

    var body: some View {
        Button {
            name = ""
            isPresented = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    }
                Text("Nova playlist")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.interactiveCard(cornerRadius: 12))
        .accessibilityLabel("Nova playlist")
        .alert("Nova playlist", isPresented: $isPresented) {
            TextField("Nome", text: $name)
            Button("Criar") {
                model.createPlaylist(name: name)
            }
            Button("Cancelar", role: .cancel) {}
        }
    }
}
