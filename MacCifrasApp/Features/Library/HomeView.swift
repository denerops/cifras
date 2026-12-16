import SwiftUI
import MacCifrasCore

struct HomeView: View {
    @Bindable var model: AppViewModel
    @State private var selectedArtistInitial: String?

    private let wideBreakpoint: CGFloat = 900
    private let contentMaxWidth: CGFloat = 1200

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

    private var favorites: [StoredSongSummary] {
        model.favoriteSongs()
    }

    private var continueSong: StoredSongSummary? {
        model.recentSongs.first
    }

    private var isLibraryEmpty: Bool {
        model.recentSongs.isEmpty && model.artists.isEmpty && favorites.isEmpty
    }

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            GeometryReader { geo in
                let isWide = geo.size.width >= wideBreakpoint

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        header
                        searchEntry

                        if model.isLibraryLoading {
                            ProgressView()
                                .controlSize(.large)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                        } else if isLibraryEmpty {
                            emptyLibrary
                            playlistsSection
                        } else {
                            if let song = continueSong {
                                continueBanner(song)
                            }

                            playlistsSection

                            if isWide {
                                HStack(alignment: .top, spacing: 36) {
                                    leftColumn
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    rightColumn
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            } else {
                                leftColumn
                                rightColumn
                            }
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 24)
                    .frame(maxWidth: contentMaxWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: availableArtistInitials) { _, letters in
            if let selectedArtistInitial, !letters.contains(selectedArtistInitial) {
                self.selectedArtistInitial = nil
            }
        }
    }

    // MARK: - Columns

    @ViewBuilder
    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !favorites.isEmpty {
                section(title: "Favoritos") {
                    LibraryGlassList(items: favorites) { song in
                        SongRow(
                            song: song,
                            imageURL: artistImageURL(for: song),
                            showsCover: true
                        ) {
                            model.openStoredSong(song)
                        }
                        .task(id: song.artistID) {
                            await ensureArtwork(for: song)
                        }
                    }
                }
            }

            if !model.recentSongs.isEmpty {
                section(title: "Recentes") {
                    LibraryGlassList(items: model.recentSongs) { song in
                        SongRow(
                            song: song,
                            imageURL: artistImageURL(for: song),
                            showsCover: true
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
    }

    @ViewBuilder
    private var rightColumn: some View {
        if !model.artists.isEmpty {
            section(title: "Artistas") {
                VStack(alignment: .leading, spacing: 10) {
                    artistLetterFilterBar

                    let visibleArtists = filteredArtists
                    if visibleArtists.isEmpty {
                        Text(
                            selectedArtistInitial == nil
                                ? "Abra uma cifra para ver artistas recentes aqui."
                                : "Nenhum artista começa com essa letra."
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 4)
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
        .buttonStyle(.plain)
        .accessibilityLabel("Continuar \(song.title), \(song.artistName)")
        .task(id: song.artistID) {
            await ensureArtwork(for: song)
        }
    }

    // MARK: - Playlists

    private var playlistsSection: some View {
        section(title: "Playlists") {
            if model.playlists.isEmpty {
                HStack(spacing: 12) {
                    CreatePlaylistButton(model: model)
                    Text("Organize cifras para o show")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(minimum: 160), spacing: 10),
                        GridItem(.flexible(minimum: 160), spacing: 10),
                    ],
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

    // MARK: - Filter / header / empty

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
            .padding(.vertical, 2)
        }
    }

    private func artistFilterTag(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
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
        Text("Biblioteca")
            .font(.largeTitle.weight(.bold))
            .foregroundStyle(.white)
    }

    private var searchEntry: some View {
        Button {
            model.openSearch()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.55))
                Text("Buscar músicas, artistas ou link")
                    .font(.body)
                    .foregroundStyle(Color.white.opacity(0.45))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.08))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Buscar (⌥Space)")
        .accessibilityLabel("Buscar músicas, artistas ou link")
    }

    private var emptyLibrary: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Nenhuma cifra salva ainda")
                .font(.title3.weight(.medium))
            Text(
                "No Safari, abra uma cifra do Cifra Club e pressione ⌥⌘C "
                    + "para trazer para o Cifras. Tudo fica salvo localmente."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.04))
        }
        .padding(.vertical, 12)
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

    // MARK: - Artwork helpers

    private func artistImageURL(for song: StoredSongSummary) -> URL? {
        model.artists.first(where: { $0.id == song.artistID })?.imageURL
    }

    private func ensureArtwork(for song: StoredSongSummary) async {
        guard let artist = model.artists.first(where: { $0.id == song.artistID }) else { return }
        await model.ensureArtistArtwork(artist)
    }
}

// MARK: - Rows

struct SongRow: View {
    let song: StoredSongSummary
    var imageURL: URL? = nil
    var showsCover: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if showsCover {
                    ArtistAvatar(name: song.artistName, imageURL: imageURL, size: 44)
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
                if !song.key.isEmpty {
                    Text(song.key)
                        .font(.subheadline.weight(.medium).monospaced())
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
            .padding(.horizontal, showsCover ? 4 : 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                ArtistAvatar(name: resolved.name, imageURL: resolved.imageURL, size: 48)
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
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        .buttonStyle(.plain)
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
        .buttonStyle(.plain)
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
