import AppKit
import SwiftUI
import MacCifrasCore

struct ArtistView: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist

    @State private var headerAppeared = false
    @State private var backdropImage: NSImage?
    @State private var isSyncingCatalog = false
    @State private var selectedInitial: String? = nil
    @State private var isSearchPresented = false
    @State private var listQuery = ""
    /// Cached catalog∪downloads — avoid hitting SQLite on every letter-tag click.
    @State private var songs: [ArtistSongListItem] = []

    private var availableInitials: [String] {
        var letters = Set<Character>()
        for song in songs {
            if let letter = Self.initialLetter(for: song.title) {
                letters.insert(letter)
            }
        }
        return letters.sorted().map(String.init)
    }

    private var filteredSongs: [ArtistSongListItem] {
        let query = listQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        // Name search spans the whole catalog; letter tags only apply when the field is empty.
        if !query.isEmpty {
            let folded = SearchText.fold(query)
            return songs.filter { SearchText.fold($0.title).contains(folded) }
        }
        guard let selectedInitial else { return songs }
        return songs.filter { Self.initialLetter(for: $0.title).map(String.init) == selectedInitial }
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
                    .glassEffect(.regular, in: .rect(cornerRadius: 18))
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
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { offset, song in
                                ArtistSongRow(song: song) {
                                    model.openArtistSong(song)
                                }
                                if offset < visibleSongs.count - 1 {
                                    Divider().opacity(0.35).padding(.leading, 12)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        // Letter changes rebuild hundreds of rows — skip list animation.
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
        .background {
            ZStack {
                LibraryAtmosphere()
                blurredBackdrop
            }
            .ignoresSafeArea()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: artist.id) {
            selectedInitial = nil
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
            if let selectedInitial, !letters.contains(selectedInitial) {
                self.selectedInitial = nil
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
                    filterTag(title: "Todas", isSelected: selectedInitial == nil) {
                        selectedInitial = nil
                    }
                    ForEach(availableInitials, id: \.self) { letter in
                        filterTag(title: letter, isSelected: selectedInitial == letter) {
                            selectedInitial = letter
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
        .buttonStyle(.plain)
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
        HStack(alignment: .center, spacing: 16) {
            ArtistAvatar(
                name: resolvedArtist.name,
                imageURL: resolvedArtist.imageURL,
                size: 88
            )
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)

            VStack(alignment: .leading, spacing: 6) {
                Text(resolvedArtist.name)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                HStack(spacing: 8) {
                    Text(headerCountText)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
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

    /// Folded A–Z initial for alphabet tags (`Água` → `A`).
    private static func initialLetter(for title: String) -> Character? {
        let folded = SearchText.fold(title)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = folded.first else { return nil }
        guard first.isLetter, first.isASCII else { return nil }
        return Character(first.uppercased())
    }
}

private struct ArtistSongRow: View {
    let song: ArtistSongListItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(song.isDownloaded ? "Salva neste Mac" : "Toque para baixar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if song.isDownloaded, !song.key.isEmpty {
                    Text(song.key)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Image(systemName: song.isDownloaded ? "chevron.right" : "arrow.down.circle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
