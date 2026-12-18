import Foundation
import MacCifrasCore
import Observation
import UIKit

enum LibraryRoute: Hashable {
    case search
    case artist(StoredArtist)
    case playlist(StoredPlaylist)
    case collection(SongCollectionKind)
    case reader
}

enum AppTab: Hashable {
    case home
    case artists
    case tuner
    case metronome
    case settings
}

@MainActor
@Observable
final class AppViewModel {
    static let defaultFontSize: Double = 15
    static let minFontSize: Double = 11
    static let maxFontSize: Double = 28

    var song: SongDocument?
    var isLoading = false
    var errorMessage: String?
    var fontSize: Double = GlobalReaderSettings.fontSize
    var transposeSemitones: Int = 0
    var selectedInstrument: InstrumentKind = GlobalReaderSettings.instrument
    var hideTablature: Bool = GlobalReaderSettings.hideTablature
    var hideChords: Bool = GlobalReaderSettings.hideChords
    var hideChordDiagrams: Bool = GlobalReaderSettings.hideChordDiagrams
    var simplifyChords: Bool = GlobalReaderSettings.simplifyChords
    var contentMode: ReaderContentMode = .full
    var scrollSpeed: Double = GlobalReaderSettings.scrollSpeed
    var isAutoScrolling = false
    var metronomeBPM: Int = GlobalReaderSettings.metronomeBPM
    var metronomeBeatsPerMeasure: Int = GlobalReaderSettings.metronomeBeatsPerMeasure
    let metronome = MetronomeEngine()
    let partituraSession = PartituraSession()
    var isControlsPresented = false
    var selectedTab: AppTab = .home

    var recentSongs: [StoredSongSummary] = []
    var artists: [StoredArtist] = []
    /// Artist id → record, rebuilt with each library snapshot.
    private(set) var artistsByID: [Int64: StoredArtist] = [:]
    /// Up to 10 artists by most recently opened song (home “Recentes” filter).
    var recentArtists: [StoredArtist] = []
    var playlists: [StoredPlaylist] = []
    var playlistMembership: Set<Int64> = []
    var favoriteSongIDs: Set<Int64> = []
    var favoriteSongs: [StoredSongSummary] = []
    /// Songs that belong to at least one playlist.
    var bookmarkedSongIDs: Set<Int64> = []
    /// Source URL currently being saved so it can be favorited or added to a playlist.
    var libraryActionURL: String?
    var performancePlaylistName: String?
    var performanceSongs: [StoredSongSummary] = []
    var currentSongNote: String = ""
    var searchQuery: String = ""
    var searchResults: LibrarySearchResults = LibrarySearchResults(artists: [], songs: [])
    var remoteSearchHits: [CifraClubSearchHit] = []
    /// Profile photos for Cifra Club hits whose search payload had no image.
    var searchArtworkBySlug: [String: URL] = [:]
    var isRemoteSearching = false
    var isSearchPresented = false
    private var searchUpdateTask: Task<Void, Never>?
    private var remoteSearchTask: Task<Void, Never>?
    private var remoteSearchGeneration = 0
    private var searchArtworkInFlight: Set<String> = []
    private var searchArtworkMisses: Set<String> = []
    private let remoteSearchClient = CifraClubSearchClient()
    var homePath: [LibraryRoute] = []
    var artistsPath: [LibraryRoute] = []
    var openURLDraft: String = ""
    var isOpenURLPresented = false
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
    private var libraryReloadGeneration = 0
    private var artworkFetchIDs: Set<Int64> = []
    private var catalogSyncIDs: Set<Int64> = []
    private var storedSongID: Int64?
    private var prefsSaveTask: Task<Void, Never>?
    private var isApplyingPrefs = false
    private var downloadProgressClearTasks: [Int64: Task<Void, Never>] = [:]

    init(store: SongStore? = nil) {
        GlobalReaderSettings.startCloudSync()
        observeCloudPreferenceChanges()
        if let store {
            self.store = store
            self.library = SongLibrary(store: store)
            if let snapshot = try? store.librarySnapshot() {
                applyLibrarySnapshot(snapshot)
            }
            fillMissingArtistArtwork()
            return
        }
        isLibraryLoading = true
        Task { await self.openPersistentStore() }
    }

    private func observeCloudPreferenceChanges() {
        NotificationCenter.default.addObserver(
            forName: .globalReaderSettingsDidChangeFromCloud,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.reloadGlobalSettingsFromDefaults()
            }
        }
    }

    func reloadGlobalSettingsFromDefaults() {
        hideTablature = GlobalReaderSettings.hideTablature
        hideChords = GlobalReaderSettings.hideChords
        hideChordDiagrams = GlobalReaderSettings.hideChordDiagrams
        simplifyChords = GlobalReaderSettings.simplifyChords
        fontSize = GlobalReaderSettings.fontSize
        scrollSpeed = GlobalReaderSettings.scrollSpeed
        metronomeBPM = GlobalReaderSettings.metronomeBPM
        metronomeBeatsPerMeasure = GlobalReaderSettings.metronomeBeatsPerMeasure
        selectedInstrument = GlobalReaderSettings.instrument
        metronome.setBPM(metronomeBPM)
        metronome.setBeatsPerMeasure(metronomeBeatsPerMeasure)
    }

    private func openPersistentStore() async {
        let result: Result<SongStore, Error> = await Task.detached(priority: .userInitiated) {
            Result { try SongStore() }
        }.value

        switch result {
        case .success(let persistent):
            store = persistent
            library = SongLibrary(store: persistent)
            libraryReloadGeneration += 1
            await loadLibrarySnapshot(generation: libraryReloadGeneration)
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
        isLibraryLoading = false
        let waiters = libraryReadyWaiters
        libraryReadyWaiters.removeAll()
        waiters.forEach { $0.resume() }
        if store != nil {
            fillMissingArtistArtwork()
        }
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

    var navigationTitle: String {
        if let song {
            return "\(song.artist) — \(song.title)"
        }
        if case .artist(let artist) = activePath.last {
            return artist.name
        }
        if case .playlist(let playlist) = activePath.last {
            return playlist.name
        }
        if case .collection(let kind) = activePath.last {
            return kind.title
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

    var capoPlayHint: String? {
        guard let song else { return nil }
        let key = SongKey.normalized(song.key)
        guard !key.isEmpty else { return nil }
        return Transpose.capoPlayHint(
            originalKey: key,
            songCapo: song.capo,
            transposeSemitones: transposeSemitones
        )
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
        beginLibraryReload(after: .zero)
    }

    /// Coalesce rapid catalog/download updates so SwiftUI is not rebuilt per song.
    func scheduleLibraryRefresh() {
        beginLibraryReload(after: .milliseconds(400))
    }

    func artist(id: Int64) -> StoredArtist? {
        artistsByID[id]
    }

    func artistImageURL(for artistID: Int64) -> URL? {
        artistsByID[artistID]?.imageURL
    }

    private func beginLibraryReload(after delay: Duration) {
        libraryRefreshTask?.cancel()
        libraryReloadGeneration += 1
        let generation = libraryReloadGeneration
        libraryRefreshTask = Task { @MainActor in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled, generation == self.libraryReloadGeneration else { return }
            await self.loadLibrarySnapshot(generation: generation)
        }
    }

    private func loadLibrarySnapshot(generation: Int) async {
        guard let store else { return }
        let result: Result<LibrarySnapshot, Error> = await Task.detached(priority: .userInitiated) {
            Result { try store.librarySnapshot() }
        }.value
        guard !Task.isCancelled, generation == libraryReloadGeneration else { return }
        switch result {
        case .success(let snapshot):
            applyLibrarySnapshot(snapshot)
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func applyLibrarySnapshot(_ snapshot: LibrarySnapshot) {
        recentSongs = snapshot.recentSongs
        artists = snapshot.artists
        recentArtists = snapshot.recentArtists
        playlists = snapshot.playlists
        favoriteSongs = snapshot.favoriteSongs
        favoriteSongIDs = snapshot.favoriteSongIDs
        bookmarkedSongIDs = snapshot.bookmarkedSongIDs
        var byID: [Int64: StoredArtist] = [:]
        byID.reserveCapacity(snapshot.artists.count + snapshot.recentArtists.count)
        for artist in snapshot.artists {
            byID[artist.id] = artist
        }
        for artist in snapshot.recentArtists where byID[artist.id] == nil {
            byID[artist.id] = artist
        }
        artistsByID = byID
    }

    func goHome() {
        leaveReader()
        isSearchPresented = false
        isControlsPresented = false
        selectedTab = .home
        homePath.removeAll()
        artistsPath.removeAll()
        refreshLibrary()
    }

    /// Pops the Home tab back to recent artists when that tab is selected.
    func showHomeRoot() {
        homePath.removeAll()
        syncReaderWithNavigationPath()
    }

    /// Leaves the reader and keeps library navigation (e.g. artist page).
    func closeReader() {
        leaveReader()
        isSearchPresented = false
        homePath.removeAll { if case .reader = $0 { return true } else { return false } }
        artistsPath.removeAll { if case .reader = $0 { return true } else { return false } }
        refreshLibrary()
    }

    /// Keeps song state in sync when the user swipes back in the navigation stack.
    func syncReaderWithNavigationPath() {
        let hasReader = [homePath, artistsPath].contains { path in
            path.contains { if case .reader = $0 { return true } else { return false } }
        }
        guard !hasReader, song != nil else { return }
        leaveReader()
        isSearchPresented = false
        refreshLibrary()
    }

    /// Opens search on the Home stack, above the library.
    func openSearch() {
        selectedTab = .home
        var path = homePath.filter { if case .reader = $0 { return false } else { return true } }
        if path.last != .search {
            path.append(.search)
        }
        homePath = path
    }

    func closeSearch() {
        isSearchPresented = false
        searchQuery = ""
        searchResults = LibrarySearchResults(artists: [], songs: [])
        remoteSearchHits = []
        remoteSearchTask?.cancel()
        isRemoteSearching = false
    }

    func openArtist(_ artist: StoredArtist) {
        leaveReader()
        isSearchPresented = false
        if !pushOnSearch(.artist(artist)) {
            replaceActivePath([.artist(artist)])
        }
    }

    func openPlaylist(_ playlist: StoredPlaylist) {
        leaveReader()
        isSearchPresented = false
        if !pushOnSearch(.playlist(playlist)) {
            replaceActivePath([.playlist(playlist)])
        }
    }

    func openCollection(_ kind: SongCollectionKind) {
        leaveReader()
        isSearchPresented = false
        selectedTab = .home
        homePath = [.collection(kind)]
    }

    /// Keeps Buscar under the result so swipe-back returns to the query.
    private func pushOnSearch(_ route: LibraryRoute) -> Bool {
        guard selectedTab == .home, homePath.contains(.search) else { return false }
        homePath = [.search, route]
        return true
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

    func toggleCurrentSongInPlaylist(_ playlistID: Int64) {
        if playlistMembership.contains(playlistID) {
            guard let songID = storedSongID, let store else { return }
            do {
                try store.removeSongFromPlaylist(playlistID: playlistID, songID: songID)
                refreshLibrary()
                playlistMembership.remove(playlistID)
            } catch { errorMessage = error.localizedDescription }
        } else {
            addCurrentSongToPlaylist(playlistID)
        }
    }

    func renamePlaylist(id: Int64, name: String) {
        guard let store else { return }
        do { try store.renamePlaylist(id: id, name: name); refreshLibrary() }
        catch { errorMessage = error.localizedDescription }
    }

    func deletePlaylist(id: Int64) {
        guard let store else { return }
        do {
            try store.deletePlaylist(id: id)
            if performancePlaylistName == playlists.first(where: { $0.id == id })?.name {
                performanceSongs = []; performancePlaylistName = nil
            }
            refreshLibrary()
        } catch { errorMessage = error.localizedDescription }
    }

    func removeSong(_ song: StoredSongSummary, fromPlaylist playlistID: Int64) {
        guard let store else { return }
        do { try store.removeSongFromPlaylist(playlistID: playlistID, songID: song.id); refreshLibrary() }
        catch { errorMessage = error.localizedDescription }
    }

    func reorderPlaylist(playlistID: Int64, songs newOrder: [StoredSongSummary]) {
        guard let store else { return }
        do { try store.reorderPlaylistSongs(playlistID: playlistID, songIDs: newOrder.map(\.id)); refreshLibrary() }
        catch { errorMessage = error.localizedDescription }
    }

    var isFavoriteCurrentSong: Bool {
        guard let storedSongID else { return false }
        return favoriteSongIDs.contains(storedSongID)
    }

    func toggleFavoriteCurrentSong() {
        guard let songID = storedSongID, let store else { return }
        do {
            try store.setFavorite(songID: songID, isFavorite: !favoriteSongIDs.contains(songID))
            refreshLibrary()
        } catch { errorMessage = error.localizedDescription }
    }

    func isFavorite(_ item: ArtistSongListItem) -> Bool {
        if let id = item.storedSongID { return favoriteSongIDs.contains(id) }
        return favoriteSongs.contains { $0.sourceURL == item.sourceURL }
    }

    func isInPlaylist(_ item: ArtistSongListItem) -> Bool {
        guard let id = item.storedSongID else { return false }
        return bookmarkedSongIDs.contains(id)
    }

    func playlistIDs(containing item: ArtistSongListItem) -> Set<Int64> {
        let id = item.storedSongID ?? (try? store?.songID(forSourceURL: item.sourceURL))
        guard let id else { return [] }
        return (try? store?.playlistIDsContaining(songID: id)) ?? []
    }

    func toggleFavorite(artistSong item: ArtistSongListItem) {
        Task { await updateArtistSong(item) { id, store in
            try store.setFavorite(songID: id, isFavorite: !self.favoriteSongIDs.contains(id))
        }}
    }

    func toggleArtistSong(_ item: ArtistSongListItem, inPlaylist playlistID: Int64) {
        Task { await updateArtistSong(item) { id, store in
            if try store.playlistIDsContaining(songID: id).contains(playlistID) {
                try store.removeSongFromPlaylist(playlistID: playlistID, songID: id)
            } else {
                try store.addSongToPlaylist(playlistID: playlistID, songID: id)
            }
        }}
    }

    func createPlaylist(named name: String, adding item: ArtistSongListItem) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task { await updateArtistSong(item) { id, store in
            let playlist = try store.createPlaylist(name: trimmed)
            try store.addSongToPlaylist(playlistID: playlist.id, songID: id)
        }}
    }

    private func updateArtistSong(
        _ item: ArtistSongListItem,
        _ change: (Int64, SongStore) throws -> Void
    ) async {
        guard let store else { return }
        do {
            let id = try await ensureStoredSongID(item)
            try change(id, store)
            refreshLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func ensureStoredSongID(_ item: ArtistSongListItem) async throws -> Int64 {
        if let id = item.storedSongID { return id }
        if let existing = try store?.songID(forSourceURL: item.sourceURL) { return existing }
        guard let library else { throw SongStoreError.notFound }
        let key = item.sourceURL.absoluteString
        libraryActionURL = key
        defer { if libraryActionURL == key { libraryActionURL = nil } }
        let id = try await library.storeRemote(urlString: key)
        refreshLibrary()
        return id
    }

    func setCurrentSongNote(_ text: String) {
        guard let songID = storedSongID, let store else { return }
        currentSongNote = text
        do { try store.setSongNote(songID: songID, text: text) }
        catch { errorMessage = error.localizedDescription }
    }

    /// Plain-text cifra with the current transposition applied, for sharing/export.
    func currentSongExportText() -> String? {
        guard let song else { return nil }
        var lines: [String] = [song.title, song.artist]
        if !displayedKey.isEmpty { lines.append("Tom: \(displayedKey)") }
        lines.append("")
        var body = ""
        for token in song.tokens {
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                body += value
            case .chord(let name), .tablatureChord(let name):
                body += ChordPresentation.resolve(
                    bodyName: name,
                    transposeSemitones: transposeSemitones,
                    song: song,
                    instrument: selectedInstrument
                ).displayName
            case .lineBreak:
                body += "\n"
            }
        }
        lines.append(body)
        return lines.joined(separator: "\n")
    }

    // MARK: Performance (setlist)

    var performanceIndex: Int? {
        guard let storedSongID else { return nil }
        return performanceSongs.firstIndex { $0.id == storedSongID }
    }

    private var startingPerformance = false

    func startPerformance(playlistName: String, songs: [StoredSongSummary], startingAt song: StoredSongSummary) {
        performancePlaylistName = playlistName
        performanceSongs = songs
        startingPerformance = true
        openStoredSong(song)
        startingPerformance = false
    }

    func openPerformanceSong(offset: Int) {
        guard let index = performanceIndex else { return }
        let target = index + offset
        guard performanceSongs.indices.contains(target) else { return }
        startingPerformance = true
        openStoredSong(performanceSongs[target])
        startingPerformance = false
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
        if !startingPerformance {
            performanceSongs = []
            performancePlaylistName = nil
        }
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
        guard let pasted = UIPasteboard.general.string else {
            errorMessage = "A área de transferência está vazia."
            return
        }
        await handlePaste(pasted)
    }

    func handlePaste(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SongLibrary.looksLikeCifraClubURL(trimmed) else {
            errorMessage = "Cole um link do Cifra Club."
            return
        }
        await load(from: trimmed)
    }

    func openIncomingURL(_ url: URL) async {
        if IncomingURLParser.isSpotifyCallback(url) { return }
        guard let cifraURL = IncomingURLParser.cifraURLString(from: url) else {
            errorMessage = "Link inválido. Use uma URL do Cifra Club."
            return
        }
        await load(from: cifraURL)
    }

    func submitOpenURLDraft() async {
        let trimmed = openURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isOpenURLPresented = false
        openURLDraft = ""
        await load(from: trimmed)
    }

    /// Runs after the text field finishes updating. Publishing results inside
    /// that update rebuilds the list under the keyboard and eventually crashes.
    func noteSearchQueryChanged() {
        searchUpdateTask?.cancel()
        let query = searchQuery
        searchUpdateTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, searchQuery == query else { return }
            updateSearch()
        }
    }

    func updateSearch() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchResults = LibrarySearchResults(artists: [], songs: [])
            remoteSearchHits = []
            remoteSearchTask?.cancel()
            remoteSearchGeneration += 1
            isRemoteSearching = false
            return
        }
        if let store {
            do {
                searchResults = try store.search(query)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        scheduleRemoteSearch(query: query)
    }

    private func scheduleRemoteSearch(query: String) {
        remoteSearchTask?.cancel()
        remoteSearchGeneration += 1
        let generation = remoteSearchGeneration
        guard query.count >= 2, !SongLibrary.looksLikeCifraClubURL(query) else {
            remoteSearchHits = []
            isRemoteSearching = false
            return
        }
        isRemoteSearching = true
        remoteSearchTask = Task { [remoteSearchClient] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, generation == remoteSearchGeneration else { return }
            do {
                let hits = try await remoteSearchClient.search(query: query, limit: 10)
                guard !Task.isCancelled, generation == remoteSearchGeneration else { return }
                let localURLs = Set(searchResults.songs.map(\.sourceURL.absoluteString))
                remoteSearchHits = hits.filter { !localURLs.contains($0.sourceURL.absoluteString) }
                isRemoteSearching = false
            } catch {
                guard !Task.isCancelled, generation == remoteSearchGeneration else { return }
                remoteSearchHits = []
                isRemoteSearching = false
            }
        }
    }

    func openRemoteSearchHit(_ hit: CifraClubSearchHit) {
        Task { await load(from: hit.sourceURL.absoluteString) }
    }

    /// Text backup of playlists, favorites and local song URLs for sharing.
    func libraryBackupText() -> String {
        var lines: [String] = ["# Cifras backup", ""]
        let favorites = favoriteSongs
        if !favorites.isEmpty {
            lines.append("## Favoritos")
            for song in favorites {
                lines.append("- \(song.artistName) — \(song.title) | \(song.sourceURL.absoluteString)")
            }
            lines.append("")
        }
        for playlist in playlists {
            lines.append("## Playlist: \(playlist.name)")
            for song in songs(for: playlist) {
                lines.append("- \(song.artistName) — \(song.title) | \(song.sourceURL.absoluteString)")
            }
            lines.append("")
        }
        if lines.count <= 2 {
            lines.append("(Biblioteca vazia)")
        }
        return lines.joined(separator: "\n")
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

    func ensureArtistCatalog(_ artist: StoredArtist) async {
        await waitUntilLibraryReady()
        guard let library else { return }
        guard !catalogSyncIDs.contains(artist.id) else { return }
        catalogSyncIDs.insert(artist.id)
        defer { catalogSyncIDs.remove(artist.id) }

        _ = await library.syncArtistCatalogIfNeeded(artist: artist)
        refreshLibrary()
    }

    /// Photo for a Cifra Club hit. Solr leaves `i` empty for some artists; the
    /// artist page still finds the picture on the profile.
    func searchImageURL(for hit: CifraClubSearchHit) -> URL? {
        if let imageURL = hit.imageURL { return imageURL }
        guard let slug = CifraClubParser.artistSlug(from: hit.sourceURL) else { return nil }
        let key = slug.lowercased()
        if let cached = searchArtworkBySlug[key] { return cached }
        let name = hit.kind == .artist ? hit.title : hit.artistName
        return matchingArtist(slug: key, name: name)?.imageURL
    }

    func ensureSearchArtwork(slug: String, name: String) async {
        let key = slug.lowercased()
        guard searchArtworkBySlug[key] == nil,
              !searchArtworkMisses.contains(key),
              !searchArtworkInFlight.contains(key)
        else { return }
        searchArtworkInFlight.insert(key)
        defer { searchArtworkInFlight.remove(key) }

        if let local = matchingArtist(slug: key, name: name) {
            await ensureArtistArtwork(local)
            if let imageURL = artistsByID[local.id]?.imageURL {
                searchArtworkBySlug[key] = imageURL
                return
            }
        }

        guard let library else {
            searchArtworkMisses.insert(key)
            return
        }
        if let imageURL = try? await library.fetchArtistProfileImage(slug: key) {
            searchArtworkBySlug[key] = imageURL
        } else {
            searchArtworkMisses.insert(key)
        }
    }

    private func matchingArtist(slug: String, name: String) -> StoredArtist? {
        if let bySlug = artists.first(where: { $0.slug?.caseInsensitiveCompare(slug) == .orderedSame }) {
            return bySlug
        }
        let folded = SearchText.fold(name)
        guard !folded.isEmpty else { return nil }
        return artists.first { SearchText.fold($0.name) == folded }
    }

    func ensureArtistArtwork(_ artist: StoredArtist) async {
        await waitUntilLibraryReady()
        guard let store, let library else { return }
        let current = artistsByID[artist.id] ?? artist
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
            // Silent — monogram fallback stays visible.
        }
    }

    private func applyArtistImage(artistID: Int64, imageURL: URL) {
        func patched(_ artist: StoredArtist) -> StoredArtist {
            artist.id == artistID ? artist.withImageURL(imageURL) : artist
        }
        artists = artists.map(patched)
        recentArtists = recentArtists.map(patched)
        if let current = artistsByID[artistID] {
            artistsByID[artistID] = current.withImageURL(imageURL)
        }
        if !searchResults.artists.isEmpty {
            searchResults = LibrarySearchResults(
                artists: searchResults.artists.map(patched),
                songs: searchResults.songs
            )
        }
    }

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
        fontSize = min(Self.maxFontSize, fontSize + 1)
        GlobalReaderSettings.fontSize = fontSize
        schedulePrefsSave()
    }

    func decreaseFont() {
        fontSize = max(Self.minFontSize, fontSize - 1)
        GlobalReaderSettings.fontSize = fontSize
        schedulePrefsSave()
    }

    func resetFontSize() {
        fontSize = Self.defaultFontSize
        GlobalReaderSettings.fontSize = fontSize
        schedulePrefsSave()
    }

    func setFontSize(_ value: Double) {
        fontSize = min(Self.maxFontSize, max(Self.minFontSize, value.rounded()))
        GlobalReaderSettings.fontSize = fontSize
        schedulePrefsSave()
    }

    func setHideTablature(_ value: Bool) {
        hideTablature = value
        GlobalReaderSettings.hideTablature = value
    }

    func setHideChords(_ value: Bool) {
        hideChords = value
        GlobalReaderSettings.hideChords = value
        if value, contentMode == .chordsOnly {
            contentMode = .full
        }
    }

    func setChordsOnly(_ enabled: Bool) {
        if enabled {
            hideChords = false
            GlobalReaderSettings.hideChords = false
            contentMode = .chordsOnly
        } else if contentMode == .chordsOnly {
            contentMode = .full
        }
    }

    func setHideChordDiagrams(_ value: Bool) {
        hideChordDiagrams = value
        GlobalReaderSettings.hideChordDiagrams = value
    }

    func setSimplifyChords(_ value: Bool) {
        simplifyChords = value
        GlobalReaderSettings.simplifyChords = value
    }

    private var tapTempoTimestamps: [Date] = []

    /// Sets the metronome BPM from repeated taps (average interval).
    func tapTempo() {
        let now = Date()
        tapTempoTimestamps = tapTempoTimestamps.filter { now.timeIntervalSince($0) < 2.5 }
        tapTempoTimestamps.append(now)
        guard tapTempoTimestamps.count >= 2,
              let first = tapTempoTimestamps.first else { return }
        let average = now.timeIntervalSince(first) / Double(tapTempoTimestamps.count - 1)
        guard average > 0 else { return }
        setMetronomeBPM(Int((60 / average).rounded()))
    }

    var displayedContentMode: ReaderContentMode {
        if hideChords { return .lyricsOnly }
        return contentMode == .chordsOnly ? .chordsOnly : .full
    }

    func setSelectedInstrument(_ value: InstrumentKind) {
        selectedInstrument = value
        GlobalReaderSettings.instrument = value
        schedulePrefsSave()
    }

    func setContentMode(_ value: ReaderContentMode) {
        contentMode = value
        schedulePrefsSave()
    }

    func setScrollSpeed(_ value: Double) {
        scrollSpeed = min(3.0, max(0.4, value))
        GlobalReaderSettings.scrollSpeed = scrollSpeed
        schedulePrefsSave()
    }

    func setMetronomeBPM(_ value: Int) {
        metronomeBPM = max(40, min(240, value))
        GlobalReaderSettings.metronomeBPM = metronomeBPM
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
        isAutoScrolling.toggle()
    }

    func notePrefsChanged() {
        schedulePrefsSave()
    }

    private func leaveReader() {
        prefsSaveTask?.cancel()
        savePrefsNow()
        metronome.stop()
        isAutoScrolling = false
        isControlsPresented = false
        partituraSession.clear()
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
        isControlsPresented = false
        chordShapeSelection.reset()

        song = document
        self.storedSongID = storedSongID
        partituraSession.prepare(songURL: document.sourceURL)
        refreshPlaylistMembership()
        currentSongNote = storedSongID.flatMap { try? store?.songNote(songID: $0) } ?? ""

        selectedInstrument = GlobalReaderSettings.instrument(available: document.availableInstruments)
        applySongTranspose(songID: storedSongID)
        metronome.setBPM(metronomeBPM)
        metronome.setBeatsPerMeasure(metronomeBeatsPerMeasure)

        pushReaderRoute()
    }

    private var activePath: [LibraryRoute] {
        switch selectedTab {
        case .artists: artistsPath
        default: homePath
        }
    }

    private func replaceActivePath(_ newPath: [LibraryRoute]) {
        switch selectedTab {
        case .artists:
            artistsPath = newPath
        default:
            homePath = newPath
        }
    }

    private func pushReaderRoute() {
        switch selectedTab {
        case .artists:
            artistsPath.removeAll { if case .reader = $0 { return true } else { return false } }
            artistsPath.append(.reader)
        default:
            homePath.removeAll { if case .reader = $0 { return true } else { return false } }
            homePath.append(.reader)
        }
    }

    /// Key change is the only control remembered per cifra.
    private func applySongTranspose(songID: Int64?) {
        isApplyingPrefs = true
        if let songID, let prefs = try? store?.loadPrefs(songID: songID) {
            transposeSemitones = max(-11, min(11, prefs.transpose))
        } else {
            transposeSemitones = 0
        }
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
            columnCount: 1,
            fontSize: fontSize,
            instrument: selectedInstrument,
            hideTablature: hideTablature,
            contentMode: contentMode,
            scrollMode: .continuous,
            scrollSpeed: scrollSpeed,
            metronomeBPM: metronomeBPM
        )
        do {
            try store.upsertPrefs(prefs)
        } catch {
            // Non-fatal.
        }
    }
}
