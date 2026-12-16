import MacCifrasCore
import SwiftUI
import UIKit

struct ArtistView: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist

    private enum ListFilter: Equatable {
        case featured
        case initial(String)
    }

    @State private var headerAppeared = false
    @State private var backdropImage: UIImage?
    @State private var isSyncingCatalog = false
    @State private var listFilter: ListFilter = .featured
    @State private var isSearchPresented = false
    @State private var listQuery = ""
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
            VStack(alignment: .leading, spacing: 16) {
                header
                    .padding(.horizontal, 16)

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
                    .padding(.horizontal, 16)
                } else {
                    filterBar
                        .padding(.horizontal, 16)

                    if isSearchPresented {
                        listSearchField
                            .padding(.horizontal, 16)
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
                        .padding(.horizontal, 16)
                    } else {
                        LibraryGlassList(items: visibleSongs) { song in
                            ArtistSongRow(song: song) {
                                model.openArtistSong(song)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 8)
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
        .navigationTitle(resolvedArtist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if !model.activeArtistDownloads.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
                }
            }
        }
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

    @ViewBuilder
    private var blurredBackdrop: some View {
        let image = backdropImage ?? coverURL.flatMap { ArtistImageCache.image(for: $0) }
        if let image {
            // Same recipe as macOS: one blurred cover filling the whole
            // page, darkened by a canvas gradient from top to bottom.
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 32, opaque: true)
                    .scaleEffect(1.35)
                    .opacity(0.42)

                LinearGradient(
                    colors: [
                        AppTheme.canvas.opacity(0.35),
                        AppTheme.canvas.opacity(0.72),
                        AppTheme.canvas.opacity(0.90),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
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
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
        }
    }

    private var listSearchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Buscar músicas…", text: $listQuery)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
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
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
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
}

private struct ArtistSongRow: View {
    let song: ArtistSongListItem
    let action: () -> Void

    /// Second line under the title: what a player needs before opening the cifra.
    private var detailText: String {
        var parts: [String] = []
        if !song.key.isEmpty { parts.append("Tom \(song.key)") }
        if song.capo > 0 { parts.append("Capo \(song.capo)") }
        if parts.isEmpty { return song.isDownloaded ? "Salva" : "Toque para baixar" }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(detailText)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)
                }

                Spacer(minLength: 12)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.35))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
