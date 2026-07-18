import Foundation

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
        return document
    }

    /// Fetches a song page only to recover a missing artist photo.
    public func fetchArtistImage(from songURL: URL) async throws -> URL? {
        let (html, _) = try await client.fetchHTML(from: songURL.absoluteString)
        return parser.artistImageURL(in: html)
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
}
