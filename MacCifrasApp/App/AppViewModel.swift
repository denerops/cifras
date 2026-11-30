import AppKit
import Foundation
import MacCifrasCore
import Observation

enum LibraryRoute: Hashable {
    case artist(StoredArtist)
    case playlist(StoredPlaylist)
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
    var hideTablature: Bool = GlobalReaderSettings.hideTablature
    var hideChords: Bool = GlobalReaderSettings.hideChords
    var hideChordDiagrams: Bool = GlobalReaderSettings.hideChordDiagrams
    var contentMode: ReaderContentMode = .full
    var scrollMode: ReaderScrollMode = .pages
    var scrollSpeed: Double = 1.0
    var isAutoScrolling = false
    var metronomeBPM: Int = 90
    var metronomeBeatsPerMeasure: Int = GlobalReaderSettings.metronomeBeatsPerMeasure
    let metronome = MetronomeEngine()

    var recentSongs: [StoredSongSummary] = []
    var artists: [StoredArtist] = []
    /// Up to 10 artists by most recently opened song (home “Recentes” filter).
    var recentArtists: [StoredArtist] = []
    var playlists: [StoredPlaylist] = []
    /// Playlist ids that contain the cifra currently open in the reader.
    var playlistMembership: Set<Int64> = []
    var searchQuery: String = ""
    var searchResults: LibrarySearchResults = LibrarySearchResults(artists: [], songs: [])
    var isSpotlightPresented = false
    var isReaderTitleHidden = false
    var path: [LibraryRoute] = []
    /// Background artist bulk-downloads keyed by artist id (toolbar indicator + list).
    var artistDownloadProgressByID: [Int64: ArtistDownloadProgress] = [:]
    let chordShapeSelection = ChordShapeSelection()

    var activeArtistDownloads: [ArtistDownloadProgress] {
        artistDownloadProgressByID.values.sorted {
            $0.artistName.localizedCaseInsensitiveCompare($1.artistName) == .orderedAscending
        }
    }

    private var library: SongLibrary?
    private var store: SongStore?
    var isLibraryLoading = false
    private var libraryReadyWaiters: [CheckedContinuation<Void, Never>] = []
    private var libraryRefreshTask: Task<Void, Never>?
    private var artworkFetchIDs: Set<Int64> = []
    private var catalogSyncIDs: Set<Int64> = []
    private var storedSongID: Int64?
    private var prefsSaveTask: Task<Void, Never>?
    private var isApplyingPrefs = false
    private var downloadProgressClearTasks: [Int64: Task<Void, Never>] = [:]

    init(store: SongStore? = nil) {
        if let store {
            self.store = store
            self.library = SongLibrary(store: store)
            refreshLibrary()
            fillMissingArtistArtwork()
            return
        }
        isLibraryLoading = true
        Task { await self.openPersistentStore() }
    }

    private func openPersistentStore() async {
        let result: Result<SongStore, Error> = await Task.detached(priority: .userInitiated) {
            Result { try SongStore() }
        }.value

        switch result {
        case .success(let persistent):
            store = persistent
            library = SongLibrary(store: persistent)
        case .failure(let error):
            let temp = FileManager.default.temporaryDirectory
                .appendingPathComponent("mac-cifras-fallback.sqlite")
            let fallback = try! SongStore(databaseURL: temp)
            store = fallback
            library = SongLibrary(store: fallback)
            errorMessage = error.localizedDescription
        }
        isLibraryLoading = false
        let waiters = libraryReadyWaiters
        libraryReadyWaiters.removeAll()
        waiters.forEach { $0.resume() }
        refreshLibrary()
        fillMissingArtistArtwork()
    }

    private func waitUntilLibraryReady() async {
        if !isLibraryLoading { return }
        await withCheckedContinuation { continuation in
            if !isLibraryLoading {
                continuation.resume()
            } else {
                libraryReadyWaiters.append(continuation)
            }
        }
    }

    var windowTitle: String {
        if let song {
            return "\(song.artist) — \(song.title)"
        }
        if case .artist(let artist) = path.last {
            return artist.name
        }
        if case .playlist(let playlist) = path.last {
            return playlist.name
        }
        return "Cifras"
    }

    var currentStoredSongID: Int64? {
        storedSongID
    }

    var isCurrentSongBookmarked: Bool {
        !playlistMembership.isEmpty
    }

    var displayedKey: String {
        guard let song else { return "" }
        let key = SongKey.normalized(song.key)
        guard !key.isEmpty else { return "" }
        return Transpose.key(key, by: transposeSemitones)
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
        libraryRefreshTask?.cancel()
        reloadLibraryNow()
    }

    /// Coalesce rapid catalog/download updates so SwiftUI is not rebuilt per song.
    func scheduleLibraryRefresh() {
        libraryRefreshTask?.cancel()
        libraryRefreshTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self.reloadLibraryNow()
        }
    }

    private func reloadLibraryNow() {
        guard let store else { return }
        do {
            recentSongs = try store.recentSongs()
            artists = try store.artists()
            recentArtists = try store.recentArtists(limit: 10)
            playlists = try store.playlists()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func goHome() {
        leaveReader()
        isSpotlightPresented = false
        isReaderTitleHidden = false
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
        leaveReader()
        isSpotlightPresented = false
        isReaderTitleHidden = false
        path = [.artist(artist)]
    }

    func openPlaylist(_ playlist: StoredPlaylist) {
        leaveReader()
        isSpotlightPresented = false
        isReaderTitleHidden = false
        path = [.playlist(playlist)]
    }

    func songs(for playlist: StoredPlaylist) -> [StoredSongSummary] {
        guard let store else { return [] }
        do {
            return try store.songsInPlaylist(playlistID: playlist.id)
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    func createPlaylist(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let store else { return }
        do {
            _ = try store.createPlaylist(name: trimmed)
            refreshLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshPlaylistMembership() {
        guard let storedSongID else {
            playlistMembership = []
            return
        }
        playlistMembership = (try? store?.playlistIDsContaining(songID: storedSongID)) ?? []
    }

    func addCurrentSongToPlaylist(_ playlistID: Int64) {
        guard let songID = storedSongID, let store else { return }
        do {
            try store.addSongToPlaylist(playlistID: playlistID, songID: songID)
            refreshLibrary()
            playlistMembership.insert(playlistID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createPlaylistAndAddCurrentSong(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let songID = storedSongID, let store else { return }
        do {
            let playlist = try store.createPlaylist(name: trimmed)
            try store.addSongToPlaylist(playlistID: playlist.id, songID: songID)
            refreshLibrary()
            playlistMembership.insert(playlist.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openArtistForCurrentSong() {
        guard let song else { return }
        do {
            if let artist = try store?.artist(named: song.artist) {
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
        Task {
            defer { isLoading = false }
            await waitUntilLibraryReady()
            guard let store else { return }

            do {
                let opened: SongLibrary.StoredOpen = try await Task.detached(priority: .userInitiated) {
                    let document = try store.loadSong(id: id)
                    if document.needsRefresh {
                        return .stale(sourceURL: document.sourceURL)
                    }
                    try store.touch(songID: id)
                    return .ready(document)
                }.value
                switch opened {
                case .stale(let sourceURL):
                    await load(from: sourceURL.absoluteString)
                case .ready(let document):
                    present(document, storedSongID: id)
                    path.removeAll()
                    refreshLibrary()
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func load(from rawURL: String) async {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        await waitUntilLibraryReady()
        guard let store, let library else { return }

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            let document = try await library.openRemote(
                urlString: trimmed,
                onBackgroundLibraryUpdate: { [weak self] in
                    self?.scheduleLibraryRefresh()
                },
                onArtistDownloadProgress: { [weak self] progress in
                    self?.upsertArtistDownloadProgress(progress)
                },
                onArtistDownloadFinished: { [weak self] artistID in
                    self?.finishArtistDownload(artistID: artistID)
                    self?.refreshLibrary()
                }
            )
            let songID = try? store.songID(forSourceURL: document.sourceURL)
            present(document, storedSongID: songID)
            path.removeAll()
            refreshLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func upsertArtistDownloadProgress(_ progress: ArtistDownloadProgress) {
        downloadProgressClearTasks[progress.artistID]?.cancel()
        downloadProgressClearTasks[progress.artistID] = nil
        artistDownloadProgressByID[progress.artistID] = progress
    }

    private func finishArtistDownload(artistID: Int64) {
        downloadProgressClearTasks[artistID]?.cancel()
        downloadProgressClearTasks[artistID] = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self.artistDownloadProgressByID.removeValue(forKey: artistID)
            self.downloadProgressClearTasks[artistID] = nil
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
        guard let store else { return }
        do {
            searchResults = try store.search(query)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func songs(for artist: StoredArtist) -> [StoredSongSummary] {
        guard let store else { return [] }
        do {
            return try store.songs(forArtistID: artist.id)
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    func songList(for artist: StoredArtist) -> [ArtistSongListItem] {
        guard let store else { return [] }
        do {
            return try store.songList(forArtistID: artist.id)
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    /// Background catalog sync when opening an artist page (stale / empty).
    func ensureArtistCatalog(_ artist: StoredArtist) async {
        await waitUntilLibraryReady()
        guard let library else { return }
        guard !catalogSyncIDs.contains(artist.id) else { return }
        catalogSyncIDs.insert(artist.id)
        defer { catalogSyncIDs.remove(artist.id) }

        _ = await library.syncArtistCatalogIfNeeded(artist: artist)
        // Refresh even when sync was skipped — openRemote may have filled the catalog
        // in a background task after the last library snapshot.
        refreshLibrary()
    }

    /// Best-effort: Cifra Club page first, then Spotify artist image when still missing.
    func ensureArtistArtwork(_ artist: StoredArtist) async {
        await waitUntilLibraryReady()
        guard let store, let library else { return }
        let current = artists.first(where: { $0.id == artist.id }) ?? artist
        guard current.imageURL == nil else { return }
        guard !artworkFetchIDs.contains(artist.id) else { return }
        artworkFetchIDs.insert(artist.id)
        defer { artworkFetchIDs.remove(artist.id) }

        let songURL = (try? store.songs(forArtistID: artist.id))?.first?.sourceURL
        let token = await SpotifyTokenStore.shared.validAccessToken()
        guard let imageURL = await library.resolveArtistImage(
            name: current.name,
            songURL: songURL,
            spotifyAccessToken: token
        ) else { return }

        do {
            try store.updateArtistImage(artistID: artist.id, imageURL: imageURL)
            applyArtistImage(artistID: artist.id, imageURL: imageURL)
        } catch {
            // Silent — monogram / cover fallback stays visible.
        }
    }

    private func applyArtistImage(artistID: Int64, imageURL: URL) {
        func patched(_ artist: StoredArtist) -> StoredArtist {
            artist.id == artistID ? artist.withImageURL(imageURL) : artist
        }
        artists = artists.map(patched)
        recentArtists = recentArtists.map(patched)
        if !searchResults.artists.isEmpty {
            searchResults = LibrarySearchResults(
                artists: searchResults.artists.map(patched),
                songs: searchResults.songs
            )
        }
    }

    /// Fill every artist still missing a photo (library launch and after Spotify connect).
    func fillMissingArtistArtwork() {
        let missing = artists.filter { $0.imageURL == nil }
        guard !missing.isEmpty else { return }
        Task {
            for artist in missing {
                await ensureArtistArtwork(artist)
            }
        }
    }

    func transpose(_ delta: Int) {
        transposeSemitones = max(-11, min(11, transposeSemitones + delta))
        schedulePrefsSave()
    }

    func resetTranspose() {
        transposeSemitones = 0
        schedulePrefsSave()
    }

    func increaseFont() {
        fontSize = min(28, fontSize + 1)
        schedulePrefsSave()
    }

    func decreaseFont() {
        fontSize = max(11, fontSize - 1)
        schedulePrefsSave()
    }

    func setColumnCount(_ value: Int) {
        columnCount = max(1, min(3, value))
        schedulePrefsSave()
    }

    func setHideTablature(_ value: Bool) {
        hideTablature = value
        GlobalReaderSettings.hideTablature = value
    }

    func setHideChords(_ value: Bool) {
        hideChords = value
        GlobalReaderSettings.hideChords = value
    }

    func setHideChordDiagrams(_ value: Bool) {
        hideChordDiagrams = value
        GlobalReaderSettings.hideChordDiagrams = value
    }

    var displayedContentMode: ReaderContentMode {
        hideChords ? .lyricsOnly : .full
    }

    func setSelectedInstrument(_ value: InstrumentKind) {
        selectedInstrument = value
        schedulePrefsSave()
    }

    func setContentMode(_ value: ReaderContentMode) {
        contentMode = value
        schedulePrefsSave()
    }

    func setScrollMode(_ value: ReaderScrollMode) {
        scrollMode = value
        if value == .pages {
            isAutoScrolling = false
        }
        schedulePrefsSave()
    }

    func setScrollSpeed(_ value: Double) {
        scrollSpeed = min(3.0, max(0.4, value))
        schedulePrefsSave()
    }

    func setFontSize(_ value: Double) {
        fontSize = min(28, max(11, value.rounded()))
        schedulePrefsSave()
    }

    func setMetronomeBPM(_ value: Int) {
        metronomeBPM = max(40, min(240, value))
        metronome.setBPM(metronomeBPM)
        schedulePrefsSave()
    }

    func setMetronomeBeats(_ value: Int) {
        metronomeBeatsPerMeasure = MetronomeMeter.clamped(value)
        GlobalReaderSettings.metronomeBeatsPerMeasure = metronomeBeatsPerMeasure
        metronome.setBeatsPerMeasure(metronomeBeatsPerMeasure)
    }

    func toggleMetronome() {
        metronome.setBPM(metronomeBPM)
        metronome.setBeatsPerMeasure(metronomeBeatsPerMeasure)
        metronome.toggle()
    }

    func toggleAutoScroll() {
        guard scrollMode == .continuous else { return }
        isAutoScrolling.toggle()
    }

    /// Call from bindings that mutate prefs fields directly (sliders/pickers).
    func notePrefsChanged() {
        schedulePrefsSave()
    }

    private func leaveReader() {
        prefsSaveTask?.cancel()
        savePrefsNow()
        metronome.stop()
        isAutoScrolling = false
        song = nil
        storedSongID = nil
        playlistMembership = []
        transposeSemitones = 0
    }

    private func present(_ document: SongDocument, storedSongID: Int64?) {
        prefsSaveTask?.cancel()
        savePrefsNow()
        metronome.stop()
        isAutoScrolling = false
        chordShapeSelection.reset()

        song = document
        self.storedSongID = storedSongID
        isReaderTitleHidden = false
        refreshPlaylistMembership()

        let preferred = document.availableInstruments.first ?? .guitar
        if let storedSongID,
           let prefs = try? store?.loadPrefs(songID: storedSongID) {
            applyPrefs(prefs, preferredInstrument: preferred)
        } else if let storedSongID {
            applyPrefs(
                .defaults(songID: storedSongID, preferredInstrument: preferred),
                preferredInstrument: preferred
            )
        } else {
            isApplyingPrefs = true
            transposeSemitones = 0
            selectedInstrument = preferred
            contentMode = .full
            scrollMode = .pages
            scrollSpeed = 1.0
            metronomeBPM = 90
            isApplyingPrefs = false
        }
        metronome.setBPM(metronomeBPM)
        metronome.setBeatsPerMeasure(metronomeBeatsPerMeasure)
    }

    private func applyPrefs(_ prefs: ReaderSongPrefs, preferredInstrument: InstrumentKind) {
        isApplyingPrefs = true
        transposeSemitones = max(-11, min(11, prefs.transpose))
        columnCount = max(1, min(3, prefs.columnCount))
        fontSize = min(28, max(11, prefs.fontSize))
        let allowed = song?.availableInstruments ?? []
        if allowed.contains(prefs.instrument) {
            selectedInstrument = prefs.instrument
        } else {
            selectedInstrument = preferredInstrument
        }
        contentMode = prefs.contentMode
        scrollMode = prefs.scrollMode
        scrollSpeed = min(3.0, max(0.4, prefs.scrollSpeed))
        metronomeBPM = max(40, min(240, prefs.metronomeBPM))
        isApplyingPrefs = false
    }

    private func schedulePrefsSave() {
        guard !isApplyingPrefs, storedSongID != nil else { return }
        prefsSaveTask?.cancel()
        prefsSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            savePrefsNow()
        }
    }

    private func savePrefsNow() {
        guard let storedSongID, song != nil, let store else { return }
        let prefs = ReaderSongPrefs(
            songID: storedSongID,
            transpose: transposeSemitones,
            columnCount: columnCount,
            fontSize: fontSize,
            instrument: selectedInstrument,
            hideTablature: hideTablature,
            contentMode: contentMode,
            scrollMode: scrollMode,
            scrollSpeed: scrollSpeed,
            metronomeBPM: metronomeBPM
        )
        do {
            try store.upsertPrefs(prefs)
        } catch {
            // Non-fatal — reader keeps working without persistence.
        }
    }
}
