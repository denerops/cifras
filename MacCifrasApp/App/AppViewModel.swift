import AppKit
import Foundation
import MacCifrasCore
import Observation

enum LibraryRoute: Hashable {
    case artist(StoredArtist)
}

@MainActor
@Observable
final class AppViewModel {
    var song: SongDocument?
    var isLoading = false
    var errorMessage: String?
    var fontSize: Double = 15
    var transposeSemitones: Int = 0
    var selectedInstrument: InstrumentKind = .guitar
    var columnCount: Int = 2
    var hideTablature: Bool = false

    var recentSongs: [StoredSongSummary] = []
    var artists: [StoredArtist] = []
    var searchQuery: String = ""
    var searchResults: LibrarySearchResults = LibrarySearchResults(artists: [], songs: [])
    var isSpotlightPresented = false
    var isReaderTitleHidden = false
    var path: [LibraryRoute] = []

    private let library: SongLibrary
    private let store: SongStore
    private var artworkFetchIDs: Set<Int64> = []
    private var catalogSyncIDs: Set<Int64> = []

    init(store: SongStore? = nil) {
        do {
            let resolved = try store ?? SongStore()
            self.store = resolved
            self.library = SongLibrary(store: resolved)
            refreshLibrary()
        } catch {
            // Fallback in-memory temp DB if Application Support fails.
            let temp = FileManager.default.temporaryDirectory
                .appendingPathComponent("mac-cifras-fallback.sqlite")
            let fallback = try! SongStore(databaseURL: temp)
            self.store = fallback
            self.library = SongLibrary(store: fallback)
            errorMessage = error.localizedDescription
            refreshLibrary()
        }
    }

    var windowTitle: String {
        if let song {
            return "\(song.artist) — \(song.title)"
        }
        if case .artist(let artist) = path.last {
            return artist.name
        }
        return "Mac Cifras"
    }


    var displayedKey: String {
        guard let song else { return "" }
        return Transpose.key(song.key, by: transposeSemitones)
    }

    var instrumentsForPicker: [InstrumentKind] {
        if let available = song?.availableInstruments, !available.isEmpty {
            return available
        }
        return InstrumentKind.allCases.filter { $0 != .unknown }
    }

    var isReading: Bool {
        song != nil
    }

    func refreshLibrary() {
        do {
            recentSongs = try store.recentSongs()
            artists = try store.artists()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func goHome() {
        isSpotlightPresented = false
        isReaderTitleHidden = false
        song = nil
        transposeSemitones = 0
        path.removeAll()
        refreshLibrary()
    }

    func openSearch() {
        searchQuery = ""
        searchResults = LibrarySearchResults(artists: [], songs: [])
        isSpotlightPresented = true
    }

    func closeSearch() {
        isSpotlightPresented = false
        searchQuery = ""
        searchResults = LibrarySearchResults(artists: [], songs: [])
    }

    func openArtist(_ artist: StoredArtist) {
        isSpotlightPresented = false
        isReaderTitleHidden = false
        song = nil
        path = [.artist(artist)]
    }

    func openArtistForCurrentSong() {
        guard let song else { return }
        do {
            if let artist = try store.artist(named: song.artist) {
                openArtist(artist)
            } else {
                errorMessage = "Artista não encontrado na biblioteca."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openStoredSong(_ summary: StoredSongSummary) {
        openStoredSong(id: summary.id)
    }

    func openSearchSong(_ song: LibrarySearchSong) {
        if let storedID = song.storedSongID {
            openStoredSong(id: storedID)
            return
        }
        Task { await load(from: song.sourceURL.absoluteString) }
    }

    func openArtistSong(_ item: ArtistSongListItem) {
        if let storedID = item.storedSongID, item.isDownloaded {
            openStoredSong(id: storedID)
            return
        }
        Task { await load(from: item.sourceURL.absoluteString) }
    }

    private func openStoredSong(id: Int64) {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            switch try library.openStored(id: id) {
            case .stale(let sourceURL):
                // Older cached parses stripped newlines / lacked tablature markers.
                Task { await load(from: sourceURL.absoluteString) }
            case .ready(let document):
                present(document)
                path.removeAll()
                refreshLibrary()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func load(from rawURL: String) async {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            let document = try await library.openRemote(urlString: trimmed)
            present(document)
            path.removeAll()
            refreshLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func pasteAndOpen() async {
        guard let pasted = NSPasteboard.general.string(forType: .string) else {
            errorMessage = "A área de transferência está vazia."
            return
        }
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SongLibrary.looksLikeCifraClubURL(trimmed) else {
            errorMessage = "Cole um link do Cifra Club."
            return
        }
        await load(from: trimmed)
    }

    func handlePaste(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SongLibrary.looksLikeCifraClubURL(trimmed) else {
            errorMessage = "Cole um link do Cifra Club."
            return
        }
        await load(from: trimmed)
    }

    /// Reads the current Safari tab and opens it if it's a Cifra Club page.
    func openFromSafari() async {
        NSApp.activate(ignoringOtherApps: true)
        do {
            let urlString = try SafariBridge.frontCifraClubURLString()
            await load(from: urlString)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Handles `maccifras://open?url=...` and direct Cifra Club links.
    func openIncomingURL(_ url: URL) async {
        if IncomingURLParser.isSpotifyCallback(url) { return }
        guard let cifraURL = IncomingURLParser.cifraURLString(from: url) else {
            errorMessage = "Link inválido. Use uma URL do Cifra Club."
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        await load(from: cifraURL)
    }

    func updateSearch() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchResults = LibrarySearchResults(artists: [], songs: [])
            return
        }
        do {
            searchResults = try store.search(query)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func songs(for artist: StoredArtist) -> [StoredSongSummary] {
        do {
            return try store.songs(forArtistID: artist.id)
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    func songList(for artist: StoredArtist) -> [ArtistSongListItem] {
        do {
            return try store.songList(forArtistID: artist.id)
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    /// Background catalog sync when opening an artist page (stale / empty).
    func ensureArtistCatalog(_ artist: StoredArtist) async {
        guard !catalogSyncIDs.contains(artist.id) else { return }
        catalogSyncIDs.insert(artist.id)
        defer { catalogSyncIDs.remove(artist.id) }

        _ = await library.syncArtistCatalogIfNeeded(artist: artist)
        // Refresh even when sync was skipped — openRemote may have filled the catalog
        // in a background task after the last library snapshot.
        refreshLibrary()
    }

    /// Best-effort: recover artist photo from a saved song page when the library has none yet.
    func ensureArtistArtwork(_ artist: StoredArtist) async {
        let current = artists.first(where: { $0.id == artist.id }) ?? artist
        guard current.imageURL == nil else { return }
        guard !artworkFetchIDs.contains(artist.id) else { return }
        artworkFetchIDs.insert(artist.id)
        defer { artworkFetchIDs.remove(artist.id) }

        guard let songURL = (try? store.songs(forArtistID: artist.id))?.first?.sourceURL else { return }

        do {
            guard let imageURL = try await library.fetchArtistImage(from: songURL) else { return }
            try store.updateArtistImage(artistID: artist.id, imageURL: imageURL)
            refreshLibrary()
            // Don't rewrite `path` — ArtistView resolves artwork from `artists` and
            // remounting the route was collapsing the song list when the image arrived.
            if !searchResults.artists.isEmpty {
                updateSearch()
            }
        } catch {
            // Silent — monogram / cover fallback stays visible.
        }
    }

    func transpose(_ delta: Int) {
        transposeSemitones = max(-11, min(11, transposeSemitones + delta))
    }

    func resetTranspose() {
        transposeSemitones = 0
    }

    func increaseFont() {
        fontSize = min(28, fontSize + 1)
    }

    func decreaseFont() {
        fontSize = max(11, fontSize - 1)
    }

    private func present(_ document: SongDocument) {
        song = document
        transposeSemitones = 0
        isReaderTitleHidden = false
        if let preferred = document.availableInstruments.first {
            selectedInstrument = preferred
        } else {
            selectedInstrument = .guitar
        }
    }
}
