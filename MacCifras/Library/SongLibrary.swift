import Foundation
import os.log

private let log = Logger(subsystem: "br.com.maccifras.core", category: "SongLibrary")

/// Opens a cifra from a remote URL or the local library (fetch → parse → persist).
@MainActor
public struct SongLibrary {
    public enum StoredOpen: Equatable, Sendable {
        case ready(SongDocument)
        case stale(sourceURL: URL)
    }

    private let client: CifraClubClient
    private let parser: CifraClubParser
    private let store: SongStore

    public init(
        client: CifraClubClient = CifraClubClient(),
        parser: CifraClubParser = CifraClubParser(),
        store: SongStore
    ) {
        self.client = client
        self.parser = parser
        self.store = store
    }

    public func openRemote(urlString: String) async throws -> SongDocument {
        let (html, url) = try await client.fetchHTML(from: urlString)
        let document = try parser.parse(html: html, sourceURL: url)
        let artistImageURL = parser.artistImageURL(in: html)
        _ = try store.upsert(song: document, artistImageURL: artistImageURL)

        // Catalog sync must not delay opening the reader.
        let songURL = document.sourceURL
        let artistName = document.artist
        Task { @MainActor in
            await self.syncArtistCatalogIfNeeded(songURL: songURL, artistName: artistName)
        }

        return document
    }

    /// Fetches a song page only to recover a missing artist photo.
    public func fetchArtistImage(from songURL: URL) async throws -> URL? {
        let (html, _) = try await client.fetchHTML(from: songURL.absoluteString)
        return parser.artistImageURL(in: html)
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

    public static func looksLikeCifraClubURL(_ value: String) -> Bool {
        (try? CifraClubClient.normalizeURL(from: value)) != nil
    }

    // MARK: - Private

    private func syncCatalog(artistID: Int64, slug: String, force: Bool) async -> Bool {
        if !force, !store.needsCatalogSync(artistID: artistID) {
            return false
        }

        do {
            let listURL = CifraClubParser.artistSongsListURL(slug: slug)
            let (html, url) = try await client.fetchHTML(from: listURL.absoluteString)
            let entries = parser.parseArtistSongList(
                html: html,
                artistSlug: slug,
                baseURL: url
            )
            guard !entries.isEmpty else {
                log.info("Artist catalog empty for slug \(slug, privacy: .public)")
                return false
            }
            try store.replaceCatalog(artistID: artistID, slug: slug, entries: entries)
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
