import AppKit
import SwiftUI
import MacCifrasCore

struct ArtistView: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist

    private enum ListFilter: Equatable {
        case featured
        case initial(String)
    }

    @State private var headerAppeared = false
    @State private var backdropImage: NSImage?
    @State private var isSyncingCatalog = false
    @State private var listFilter: ListFilter = .featured
    @State private var isSearchPresented = false
    @State private var listQuery = ""
    /// Cached catalog∪downloads — avoid hitting SQLite on every letter-tag click.
    @State private var songs: [ArtistSongListItem] = []

    private var availableInitials: [String] {
        var letters = Set<Character>()
        for song in songs {
            if let letter = SearchText.initialLetter(for: song.title) {
                letters.insert(letter)
            }
        }
        return letters.sorted().map(String.init)
    }

    private var filteredSongs: [ArtistSongListItem] {
        let query = listQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            let folded = SearchText.fold(query)
            return songs.filter { SearchText.fold($0.title).contains(folded) }
        }
        switch listFilter {
        case .featured:
            let featured = songs
                .filter { $0.featuredRank != nil }
                .sorted { ($0.featuredRank ?? 0) < ($1.featuredRank ?? 0) }
            return featured.isEmpty ? songs : featured
        case .initial(let letter):
            return songs.filter { SearchText.initialLetter(for: $0.title).map(String.init) == letter }
        }
    }

    private var resolvedArtist: StoredArtist {
        model.artists.first(where: { $0.id == artist.id }) ?? artist
    }

    private var coverURL: URL? {
        resolvedArtist.imageURL.map(ArtistArtwork.coverURL(from:))
    }

    private var headerCountText: String {
        let total = max(songs.count, resolvedArtist.listCount)
        let downloaded = resolvedArtist.songCount
        if total == 0 {
            return "Nenhuma música"
        }
        if downloaded == total {
            return total == 1 ? "1 música" : "\(total) músicas"
        }
        return "\(total) músicas · \(downloaded) salvas"
    }

    var body: some View {
        let visibleSongs = filteredSongs

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if songs.isEmpty {
                    ContentUnavailableView(
                        isSyncingCatalog ? "Buscando cifras…" : "Sem músicas",
                        systemImage: "music.note",
                        description: Text(
                            isSyncingCatalog
                                ? "Carregando a lista completa deste artista."
                                : "Este artista ainda não tem cifras na biblioteca."
                        )
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .libraryGlassCard(cornerRadius: 18)
                } else {
                    filterBar

                    if isSearchPresented {
                        listSearchField
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if visibleSongs.isEmpty {
                        ContentUnavailableView(
                            "Nenhum resultado",
                            systemImage: "magnifyingglass",
                            description: Text("Nenhuma música corresponde ao filtro atual.")
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                        .libraryGlassCard(cornerRadius: 18)
                    } else {
                        LibraryGlassList(items: visibleSongs) { song in
                            ArtistSongRow(model: model, song: song) {
                                model.openArtistSong(song)
                            }
                        }
                        // Letter changes rebuild the rows — skip list animation.
                        .transaction { transaction in
                            if listQuery.isEmpty {
                                transaction.animation = nil
                            }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
            .animation(.smooth(duration: 0.18), value: isSearchPresented)
        }
        .scrollContentBackground(.hidden)
        .background {
            ZStack {
                LibraryAtmosphere()
                blurredBackdrop
            }
            .ignoresSafeArea()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: artist.id) {
            listFilter = .featured
            listQuery = ""
            isSearchPresented = false
            reloadSongs()
            await model.ensureArtistArtwork(artist)
            await loadBackdrop()
            withAnimation(.easeOut(duration: 0.35)) {
                headerAppeared = true
            }
            isSyncingCatalog = true
            await model.ensureArtistCatalog(artist)
            isSyncingCatalog = false
            reloadSongs()
        }
        .task(id: coverURL?.absoluteString) {
            await loadBackdrop()
        }
        .onChange(of: resolvedArtist.songCount) { _, _ in
            reloadSongs()
        }
        .onChange(of: resolvedArtist.catalogCount) { _, _ in
            reloadSongs()
        }
        .onChange(of: availableInitials) { _, letters in
            if case .initial(let letter) = listFilter, !letters.contains(letter) {
                listFilter = .featured
            }
        }
    }

    private func reloadSongs() {
        songs = model.songList(for: artist)
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    filterTag(title: "Mais exibidas", isSelected: listFilter == .featured) {
                        listFilter = .featured
                    }
                    ForEach(availableInitials, id: \.self) { letter in
                        filterTag(title: letter, isSelected: listFilter == .initial(letter)) {
                            listFilter = .initial(letter)
                        }
                    }
                }
                .padding(.vertical, 2)
            }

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
        }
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
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    private func filterTag(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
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
                // Whole capsule is tappable, not just the glyph.
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.interactivePill)
    }

    private func loadBackdrop() async {
        guard let coverURL else {
            backdropImage = nil
            return
        }
        if let cached = ArtistImageCache.image(for: coverURL) {
            backdropImage = cached
            return
        }
        backdropImage = await ArtistImageCache.image(from: coverURL)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ArtistAvatar(
                name: resolvedArtist.name,
                imageURL: resolvedArtist.imageURL,
                size: 72
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(resolvedArtist.name)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                HStack(spacing: 6) {
                    Text(headerCountText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.62))
                    if isSyncingCatalog {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .opacity(headerAppeared ? 1 : 0)
        .offset(y: headerAppeared ? 0 : 8)
    }

    @ViewBuilder
    private var blurredBackdrop: some View {
        let image = backdropImage ?? coverURL.flatMap { ArtistImageCache.image(for: $0) }
        if let image {
            GeometryReader { geo in
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 32, opaque: true)
                    .scaleEffect(1.35)
                    .opacity(0.42)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            colors: [
                                AppTheme.canvas.opacity(0.35),
                                AppTheme.canvas.opacity(0.72),
                                AppTheme.canvas.opacity(0.94),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

}

private struct ArtistSongRow: View {
    @Bindable var model: AppViewModel
    let song: ArtistSongListItem
    let action: () -> Void
    @State private var isHovering = false
    @State private var isPlaylistPresented = false
    @State private var isNewPlaylistPresented = false
    @State private var newPlaylistName = ""

    private var showsActions: Bool {
        isHovering
            || isPlaylistPresented
            || isNewPlaylistPresented
            || model.libraryActionURL == song.sourceURL.absoluteString
    }

    private var version: CifraVersionKind {
        CifraVersionKind(sourceURL: song.sourceURL)
    }

    /// Tom and capo when we already know them. Version is an icon, not a status word.
    private var playingCaption: String? {
        var parts: [String] = []
        if !song.key.isEmpty { parts.append("Tom \(song.key)") }
        if song.capo > 0 { parts.append("Capo \(song.capo)") }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 2) {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let playingCaption {
                            Text(playingCaption)
                                .font(.system(size: 13))
                                .foregroundStyle(Color.white.opacity(0.55))
                                .lineLimit(1)
                        }
                        CifraVersionIcon(kind: version)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityText)

            if showsActions {
                songActions
                    .padding(.top, -2)
                    .transition(.opacity)
            }

            Color.clear
                .frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(Rectangle())
                .onTapGesture(perform: action)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(isHovering || isPlaylistPresented ? 0.06 : 0))
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .animation(.easeOut(duration: 0.12), value: showsActions)
    }

    @ViewBuilder
    private var songActions: some View {
        if model.libraryActionURL == song.sourceURL.absoluteString {
            ProgressView()
                .controlSize(.small)
                .frame(width: 28, height: 28)
        } else {
            HStack(spacing: 2) {
            Button {
                model.toggleFavorite(artistSong: song)
            } label: {
                Image(systemName: model.isFavorite(song) ? "heart.fill" : "heart")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(model.isFavorite(song) ? AppTheme.accent : Color.white.opacity(0.45))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.interactiveIcon)
            .help(model.isFavorite(song) ? "Remover dos favoritos" : "Favoritar")
            .accessibilityLabel(model.isFavorite(song) ? "Remover dos favoritos" : "Favoritar")

            Button {
                isPlaylistPresented.toggle()
            } label: {
                Image(systemName: model.isInPlaylist(song) ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(model.isInPlaylist(song) ? AppTheme.accent : Color.white.opacity(0.45))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.interactiveIcon)
            .help("Salvar na playlist")
            .accessibilityLabel("Salvar na playlist")
            .popover(isPresented: $isPlaylistPresented, arrowEdge: .trailing) {
                playlistPopover
            }
            .alert("Nova playlist", isPresented: $isNewPlaylistPresented) {
                TextField("Nome", text: $newPlaylistName)
                Button("Criar") {
                    model.createPlaylist(named: newPlaylistName, adding: song)
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("\(song.title) será adicionada à playlist.")
            }
            }
        }
    }

    private var playlistPopover: some View {
        VStack(alignment: .leading, spacing: 2) {
            if model.playlists.isEmpty {
                Text("Nenhuma playlist ainda")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
            }
            ForEach(model.playlists) { playlist in
                Button {
                    model.toggleArtistSong(song, inPlaylist: playlist.id)
                } label: {
                    HStack(spacing: 12) {
                        Text(playlist.name)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if model.playlistIDs(containing: song).contains(playlist.id) {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Divider()
            Button {
                newPlaylistName = ""
                isPlaylistPresented = false
                isNewPlaylistPresented = true
            } label: {
                Label("Nova playlist", systemImage: "plus")
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(6)
        .frame(minWidth: 200)
    }

    private var accessibilityText: String {
        var parts = [song.title]
        if let playingCaption { parts.append(playingCaption) }
        parts.append(version.displayName)
        return parts.joined(separator: ", ")
    }
}

/// Small mark for the chart version: cifra, simplificada, baixo, bateria.
private struct CifraVersionIcon: View {
    let kind: CifraVersionKind

    var body: some View {
        mark
            .foregroundStyle(AppTheme.chord.opacity(0.9))
            .frame(width: 16, height: 16)
            .help(kind.displayName)
            .accessibilityLabel(kind.displayName)
    }

    @ViewBuilder
    private var mark: some View {
        switch kind {
        case .cifra:
            Image(systemName: "guitars")
                .font(.system(size: 12, weight: .semibold))
        case .simplified:
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 11, weight: .bold))
        case .bass:
            BassVersionMark()
        case .drums:
            DrumsVersionMark()
        case .other:
            Image(systemName: "music.note")
                .font(.system(size: 12, weight: .semibold))
        }
    }
}

private struct BassVersionMark: View {
    var body: some View {
        Canvas { context, size in
            let neck = CGRect(
                x: size.width * 0.44,
                y: 0,
                width: max(1.5, size.width * 0.12),
                height: size.height * 0.58
            )
            let body = CGRect(
                x: size.width * 0.16,
                y: size.height * 0.46,
                width: size.width * 0.68,
                height: size.height * 0.52
            )
            context.fill(Path(roundedRect: neck, cornerRadius: 1), with: .foreground)
            context.fill(Path(ellipseIn: body), with: .foreground)
        }
    }
}

private struct DrumsVersionMark: View {
    var body: some View {
        Canvas { context, size in
            let left = CGRect(x: 0, y: size.height * 0.38, width: size.width * 0.5, height: size.height * 0.4)
            let right = CGRect(
                x: size.width * 0.4,
                y: size.height * 0.46,
                width: size.width * 0.58,
                height: size.height * 0.46
            )
            context.stroke(Path(ellipseIn: left), with: .foreground, lineWidth: 1.2)
            context.stroke(Path(ellipseIn: right), with: .foreground, lineWidth: 1.2)
            var sticks = Path()
            sticks.move(to: CGPoint(x: size.width * 0.12, y: size.height * 0.12))
            sticks.addLine(to: CGPoint(x: size.width * 0.48, y: size.height * 0.48))
            sticks.move(to: CGPoint(x: size.width * 0.9, y: size.height * 0.08))
            sticks.addLine(to: CGPoint(x: size.width * 0.42, y: size.height * 0.5))
            context.stroke(sticks, with: .foreground, style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
        }
    }
}
