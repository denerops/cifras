import SwiftUI
import MacCifrasCore

struct HomeView: View {
    @Bindable var model: AppViewModel
    @State private var selectedArtistInitial: String?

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

    var body: some View {
        let visibleArtists = filteredArtists

        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header

                    if model.isLibraryLoading {
                        ProgressView()
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                    } else if model.recentSongs.isEmpty && model.artists.isEmpty && model.favoriteSongs().isEmpty {
                        emptyLibrary
                    } else {
                        let favorites = model.favoriteSongs()
                        if !favorites.isEmpty {
                            section(title: "Favoritos") {
                                LibraryGlassList(items: favorites) { song in
                                    SongRow(song: song) {
                                        model.openStoredSong(song)
                                    }
                                }
                            }
                        }

                        if !model.recentSongs.isEmpty {
                            section(title: "Recentes") {
                                LibraryGlassList(items: model.recentSongs) { song in
                                    SongRow(song: song) {
                                        model.openStoredSong(song)
                                    }
                                }
                            }
                        }

                        if !model.artists.isEmpty {
                            section(title: "Artistas") {
                                VStack(alignment: .leading, spacing: 10) {
                                    artistLetterFilterBar

                                    if visibleArtists.isEmpty {
                                        ContentUnavailableView(
                                            "Nenhum artista",
                                            systemImage: "person.2",
                                            description: Text(
                                                selectedArtistInitial == nil
                                                    ? "Abra uma cifra para ver artistas recentes aqui."
                                                    : "Nenhum artista começa com essa letra."
                                            )
                                        )
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 28)
                                        .libraryGlassCard()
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

                    if !model.isLibraryLoading {
                    section(title: "Playlists") {
                            VStack(alignment: .leading, spacing: 10) {
                                if model.playlists.isEmpty {
                                    ContentUnavailableView(
                                        "Nenhuma playlist",
                                        systemImage: "music.note.list",
                                        description: Text("Crie playlists para organizar suas cifras favoritas.")
                                    )
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 28)
                                    .libraryGlassCard()
                                } else {
                                    LibraryGlassList(items: model.playlists) { playlist in
                                        PlaylistRow(playlist: playlist) {
                                            model.openPlaylist(playlist)
                                        }
                                    }
                                }
                                HStack {
                                    CreatePlaylistButton(model: model)
                                    Spacer()
                                }
                                .padding(.horizontal, 4)
                            }
                    }
                    }
                }
                .padding(24)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollContentBackground(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: availableArtistInitials) { _, letters in
            if let selectedArtistInitial, !letters.contains(selectedArtistInitial) {
                self.selectedArtistInitial = nil
            }
        }
    }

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
        .libraryGlassCard(cornerRadius: 20)
        .padding(.vertical, 40)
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
}

struct SongRow: View {
    let song: StoredSongSummary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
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
            .padding(.horizontal, 16)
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
            .padding(.horizontal, 16)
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
