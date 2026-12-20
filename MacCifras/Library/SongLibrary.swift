import Foundation
import os.log

private let log = Logger(subsystem: "br.com.maccifras.core", category: "SongLibrary")

/// Ensures at most one bulk download runs per artist at a time.
private actor ArtistBulkDownloadGate {
    static let shared = ArtistBulkDownloadGate()
    private var inFlight: Set<Int64> = []

    func tryBegin(_ artistID: Int64) -> Bool {
        if inFlight.contains(artistID) { return false }
        inFlight.insert(artistID)
        return true
    }

    func end(_ artistID: Int64) {
        inFlight.remove(artistID)
    }
}

/// Opens a cifra from a remote URL or the local library (fetch → parse → persist).
@MainActor
public struct SongLibrary {
    public enum StoredOpen: Equatable, Sendable {
        case ready(SongDocument)
        case stale(sourceURL: URL)
    }

    /// Pause between bulk song downloads to avoid hammering Cifra Club.
    public static let artistDownloadDelayNanoseconds: UInt64 = 500_000_000

    private let client: CifraClubClient
    private let parser: CifraClubParser
    private let store: SongStore
    private let spotify: SpotifyClient

    public init(
        client: CifraClubClient = CifraClubClient(),
        parser: CifraClubParser = CifraClubParser(),
        store: SongStore,
        spotify: SpotifyClient = SpotifyClient()
    ) {
        self.client = client
        self.parser = parser
        self.store = store
        self.spotify = spotify
    }

    /// Fetches one cifra, saves it, then background-syncs the artist catalog and
    /// downloads every remaining song for that artist.
    ///
    /// - Parameter onBackgroundLibraryUpdate: Called on the main actor after the catalog
    ///   sync and after each saved song so the UI can refresh (does not block the reader).
    /// - Parameter onArtistDownloadProgress: Per-artist bulk-download progress updates.
    /// - Parameter onArtistDownloadFinished: Fired when that artist’s bulk job ends (success or empty).
    public func openRemote(
        urlString: String,
        onBackgroundLibraryUpdate: (@MainActor () -> Void)? = nil,
        onArtistDownloadProgress: (@MainActor (ArtistDownloadProgress) -> Void)? = nil,
        onArtistDownloadFinished: (@MainActor (Int64) -> Void)? = nil
    ) async throws -> SongDocument {
        let document = try await fetchAndStore(urlString: urlString, touchAccess: true)

        // Catalog sync + bulk download must not delay opening the reader.
        let songURL = document.sourceURL
        let artistName = document.artist
        Task { @MainActor in
            await self.syncArtistCatalogIfNeeded(songURL: songURL, artistName: artistName)
            onBackgroundLibraryUpdate?()

            guard let artist = try? self.store.artist(named: artistName) else { return }
            await self.downloadPendingArtistSongs(
                artistID: artist.id,
                skipping: songURL,
                onSongSaved: onBackgroundLibraryUpdate,
                onProgress: onArtistDownloadProgress,
                onFinished: onArtistDownloadFinished
            )
            onBackgroundLibraryUpdate?()
        }

        return document
    }

    /// Downloads catalog songs that are not yet stored locally.
    /// Returns the number of newly saved songs.
    @discardableResult
    public func downloadPendingArtistSongs(
        artistID: Int64,
        skipping alreadySaved: URL? = nil,
        delayNanoseconds: UInt64 = SongLibrary.artistDownloadDelayNanoseconds,
        onSongSaved: (@MainActor () -> Void)? = nil,
        onProgress: (@MainActor (ArtistDownloadProgress) -> Void)? = nil,
        onFinished: (@MainActor (Int64) -> Void)? = nil
    ) async -> Int {
        guard await ArtistBulkDownloadGate.shared.tryBegin(artistID) else {
            log.info("Artist bulk download already in flight for id \(artistID, privacy: .public)")
            return 0
        }

        let saved = await performPendingArtistDownloads(
            artistID: artistID,
            skipping: alreadySaved,
            delayNanoseconds: delayNanoseconds,
            onSongSaved: onSongSaved,
            onProgress: onProgress
        )
        await ArtistBulkDownloadGate.shared.end(artistID)
        if saved != nil {
            onFinished?(artistID)
        }
        return saved ?? 0
    }

    /// Returns `nil` when there was nothing to download (no progress UI).
    private func performPendingArtistDownloads(
        artistID: Int64,
        skipping alreadySaved: URL?,
        delayNanoseconds: UInt64,
        onSongSaved: (@MainActor () -> Void)?,
        onProgress: (@MainActor (ArtistDownloadProgress) -> Void)?
    ) async -> Int? {
        let artistName = (try? store.artist(id: artistID))?.name ?? "Artista"
        let pending: [URL]
        do {
            pending = try store.songList(forArtistID: artistID)
                .filter { !$0.isDownloaded }
                .map(\.sourceURL)
                .filter { url in
                    guard let alreadySaved else { return true }
                    return url.absoluteString != alreadySaved.absoluteString
                }
        } catch {
            log.error(
                "Failed to list pending artist songs: \(error.localizedDescription, privacy: .public)"
            )
            return nil
        }

        guard !pending.isEmpty else { return nil }

        log.info(
            "Downloading \(pending.count, privacy: .public) pending songs for artist id \(artistID, privacy: .public)"
        )

        let total = pending.count
        onProgress?(
            ArtistDownloadProgress(
                artistID: artistID,
                artistName: artistName,
                completed: 0,
                total: total
            )
        )

        var saved = 0
        var completed = 0
        var didFetch = false
        for url in pending {
            do {
                if try store.songID(forSourceURL: url) != nil {
                    completed += 1
                    onProgress?(
                        ArtistDownloadProgress(
                            artistID: artistID,
                            artistName: artistName,
                            completed: completed,
                            total: total
                        )
                    )
                    continue
                }
            } catch {
                // Lookup failed — still try to download.
            }

            if didFetch, delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            didFetch = true

            do {
                _ = try await fetchAndStore(urlString: url.absoluteString, touchAccess: false)
                saved += 1
                onSongSaved?()
            } catch {
                log.error(
                    "Artist song download failed (\(url.absoluteString, privacy: .public)): \(error.localizedDescription, privacy: .public)"
                )
            }
            completed += 1
            onProgress?(
                ArtistDownloadProgress(
                    artistID: artistID,
                    artistName: artistName,
                    completed: completed,
                    total: total
                )
            )
        }

        log.info(
            "Artist bulk download finished: saved \(saved, privacy: .public)/\(pending.count, privacy: .public) for id \(artistID, privacy: .public)"
        )
        return saved
    }

    /// Fetches a song page only to recover a missing artist photo.
    public func fetchArtistImage(from songURL: URL) async throws -> URL? {
        let (html, _) = try await client.fetchHTML(from: songURL.absoluteString)
        return parser.artistImageURL(in: html)
    }

    /// Artist photo from the artist profile page (`og:image`).
    public func fetchArtistProfileImage(slug: String) async throws -> URL? {
        let profileURL = CifraClubParser.artistPageURL(slug: slug)
        let (html, _) = try await client.fetchHTML(from: profileURL.absoluteString)
        return parser.artistProfileImageURL(in: html)
    }

    /// Cifra Club song page first, then the artist profile page, then Spotify
    /// artist search when a token is available.
    public func resolveArtistImage(
        name: String,
        songURL: URL?,
        spotifyAccessToken: String?
    ) async -> URL? {
        if let songURL, let imageURL = try? await fetchArtistImage(from: songURL) {
            return imageURL
        }
        if let songURL,
           let slug = CifraClubParser.artistSlug(from: songURL),
           let imageURL = try? await fetchArtistProfileImage(slug: slug) {
            return imageURL
        }
        guard let spotifyAccessToken, !spotifyAccessToken.isEmpty else { return nil }
        return try? await spotify.searchArtistImage(name: name, accessToken: spotifyAccessToken)
    }

    /// Loads `/{slug}/musicas.html` when the local catalog is missing or stale.
    @discardableResult
    public func syncArtistCatalogIfNeeded(
        songURL: URL,
        artistName: String,
        force: Bool = false
    ) async -> Bool {
        guard let slug = CifraClubParser.artistSlug(from: songURL) else { return false }
        guard let artist = try? store.artist(named: artistName) else { return false }
        return await syncCatalog(artistID: artist.id, slug: slug, force: force)
    }

    /// Sync using a stored artist (e.g. when opening the artist page).
    @discardableResult
    public func syncArtistCatalogIfNeeded(artist: StoredArtist, force: Bool = false) async -> Bool {
        let slug: String?
        if let existing = artist.slug, !existing.isEmpty {
            slug = existing
        } else if let songURL = try? store.songs(forArtistID: artist.id).first?.sourceURL {
            slug = CifraClubParser.artistSlug(from: songURL)
        } else {
            slug = nil
        }
        guard let slug else { return false }
        return await syncCatalog(artistID: artist.id, slug: slug, force: force)
    }

    public func openStored(id: Int64) throws -> StoredOpen {
        let document = try store.loadSong(id: id)
        if document.needsRefresh {
            return .stale(sourceURL: document.sourceURL)
        }
        try store.touch(songID: id)
        return .ready(document)
    }

    /// Saves one remote cifra without opening the reader or touching Recentes.
    @discardableResult
    public func storeRemote(urlString: String) async throws -> Int64 {
        let document = try await fetchAndStore(urlString: urlString, touchAccess: false)
        guard let id = try store.songID(forSourceURL: document.sourceURL) else {
            throw SongStoreError.notFound
        }
        return id
    }

    public static func looksLikeCifraClubURL(_ value: String) -> Bool {
        (try? CifraClubClient.normalizeURL(from: value)) != nil
    }

    // MARK: - Private

    private func fetchAndStore(urlString: String, touchAccess: Bool) async throws -> SongDocument {
        let (html, url) = try await client.fetchHTML(from: urlString)
        let store = self.store
        return try await Task.detached(priority: .userInitiated) {
            let parser = CifraClubParser()
            let document = try parser.parse(html: html, sourceURL: url)
            let artistImageURL = parser.artistImageURL(in: html)
            _ = try store.upsert(
                song: document,
                artistImageURL: artistImageURL,
                touchAccess: touchAccess
            )
            return document
        }.value
    }

    private func syncCatalog(artistID: Int64, slug: String, force: Bool) async -> Bool {
        if !force, !store.needsCatalogSync(artistID: artistID) {
            return false
        }

        do {
            // `/{slug}/musicas.html` is only the first page (50 songs). The full
            // catalog continues at `/explorar/musicas/?artist=<id>&page=2…`;
            // without it, syncing would shrink a complete catalog to 50 entries.
            let listURL = CifraClubParser.artistSongsListURL(slug: slug)
            let (listHTML, listBase) = try await client.fetchHTML(from: listURL.absoluteString)
            var fullEntries = await Task.detached(priority: .userInitiated) {
                CifraClubParser().parseArtistSongList(
                    html: listHTML,
                    artistSlug: slug,
                    baseURL: listBase
                )
            }.value
            guard !fullEntries.isEmpty else {
                log.info("Artist catalog empty for slug \(slug, privacy: .public)")
                return false
            }

            if let numericID = CifraClubParser.artistNumericID(in: listHTML) {
                var seen = Set(fullEntries.map(\.sourceURL.absoluteString))
                var page = 2
                var completed = false
                while page <= 80 {
                    try? await Task.sleep(nanoseconds: SongLibrary.artistDownloadDelayNanoseconds)
                    let pageURL = CifraClubParser.artistExploreURL(artistID: numericID, page: page)
                    let (pageHTML, pageBase) = try await client.fetchHTML(url: pageURL)
                    let pageEntries = await Task.detached(priority: .userInitiated) {
                        CifraClubParser().parseArtistSongList(
                            html: pageHTML,
                            artistSlug: slug,
                            baseURL: pageBase
                        )
                    }.value
                    let fresh = pageEntries.filter {
                        seen.insert($0.sourceURL.absoluteString).inserted
                    }
                    if fresh.isEmpty {
                        completed = true
                        break
                    }
                    fullEntries.append(contentsOf: fresh)
                    page += 1
                }
                // A partial catalog must not replace a complete one (or stamp the TTL).
                guard completed else {
                    log.error("Artist catalog pagination incomplete for slug \(slug, privacy: .public)")
                    return false
                }
                fullEntries = fullEntries.enumerated().map { index, entry in
                    ArtistCatalogEntry(
                        title: entry.title,
                        sourceURL: entry.sourceURL,
                        sortIndex: index,
                        featuredRank: entry.featuredRank,
                        hitsWeek: entry.hitsWeek
                    )
                }
            }

            var featuredByURL: [String: (rank: Int, hits: Int)] = [:]
            var genre: String?
            do {
                let profileURL = CifraClubParser.artistPageURL(slug: slug)
                let (profileHTML, profileBase) = try await client.fetchHTML(from: profileURL.absoluteString)
                let profile = await Task.detached(priority: .userInitiated) { () -> ([ArtistFeaturedSong], String?) in
                    let parser = CifraClubParser()
                    return (
                        parser.parseArtistFeaturedSongs(
                            html: profileHTML,
                            artistSlug: slug,
                            baseURL: profileBase
                        ),
                        parser.artistGenre(in: profileHTML)
                    )
                }.value
                let featured = profile.0
                genre = profile.1
                for (rank, song) in featured.enumerated() {
                    featuredByURL[song.sourceURL.absoluteString] = (rank, song.hitsWeek)
                }
                log.info(
                    "Parsed \(featured.count, privacy: .public) featured songs for \(slug, privacy: .public)"
                )
            } catch {
                log.error(
                    "Artist featured sync failed for \(slug, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }

            let entries = fullEntries.map { entry in
                let featured = featuredByURL[entry.sourceURL.absoluteString]
                return ArtistCatalogEntry(
                    title: entry.title,
                    sourceURL: entry.sourceURL,
                    sortIndex: entry.sortIndex,
                    featuredRank: featured?.rank,
                    hitsWeek: featured?.hits
                )
            }

            let store = self.store
            try await Task.detached(priority: .utility) {
                try store.replaceCatalog(artistID: artistID, slug: slug, entries: entries)
                if let genre, !genre.isEmpty {
                    try store.updateArtistGenre(artistID: artistID, genre: genre)
                }
            }.value
            log.info(
                "Synced \(entries.count, privacy: .public) catalog songs for \(slug, privacy: .public)"
            )
            return true
        } catch {
            log.error(
                "Artist catalog sync failed: \(error.localizedDescription, privacy: .public)"
            )
            return false
        }
    }
}
