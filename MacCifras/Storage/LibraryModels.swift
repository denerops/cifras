import Foundation

public struct StoredSongSummary: Identifiable, Hashable, Sendable {
    public let id: Int64
    public let externalID: String
    public let title: String
    public let artistID: Int64
    public let artistName: String
    public let sourceURL: URL
    public let key: String
    public let capo: Int
    public let accessedAt: Date

    public init(
        id: Int64,
        externalID: String,
        title: String,
        artistID: Int64,
        artistName: String,
        sourceURL: URL,
        key: String,
        capo: Int,
        accessedAt: Date
    ) {
        self.id = id
        self.externalID = externalID
        self.title = title
        self.artistID = artistID
        self.artistName = artistName
        self.sourceURL = sourceURL
        self.key = key
        self.capo = capo
        self.accessedAt = accessedAt
    }
}

public struct StoredArtist: Identifiable, Hashable, Sendable {
    public let id: Int64
    public let name: String
    /// Locally downloaded cifras.
    public let songCount: Int
    /// Entries from the remote artist catalog (0 if never synced).
    public let catalogCount: Int
    public let imageURL: URL?
    public let slug: String?
    public let catalogSyncedAt: Date?
    /// Musical style from the Cifra Club artist page (`Estilo musical`), nil until synced.
    public let genre: String?

    public init(
        id: Int64,
        name: String,
        songCount: Int,
        catalogCount: Int = 0,
        imageURL: URL? = nil,
        slug: String? = nil,
        catalogSyncedAt: Date? = nil,
        genre: String? = nil
    ) {
        self.id = id
        self.name = name
        self.songCount = songCount
        self.catalogCount = catalogCount
        self.imageURL = imageURL
        self.slug = slug
        self.catalogSyncedAt = catalogSyncedAt
        self.genre = genre
    }

    public var listCount: Int {
        max(songCount, catalogCount)
    }

    public func withImageURL(_ imageURL: URL) -> StoredArtist {
        StoredArtist(
            id: id,
            name: name,
            songCount: songCount,
            catalogCount: catalogCount,
            imageURL: imageURL,
            slug: slug,
            catalogSyncedAt: catalogSyncedAt,
            genre: genre
        )
    }
}

public struct StoredPlaylist: Identifiable, Hashable, Sendable {
    public let id: Int64
    public let name: String
    public let songCount: Int
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: Int64,
        name: String,
        songCount: Int,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.songCount = songCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Spotlight hit: downloaded cifra and/or catalog stub (open by URL when not downloaded).
public struct LibrarySearchSong: Identifiable, Hashable, Sendable {
    public var id: String { sourceURL.absoluteString }

    public let storedSongID: Int64?
    public let title: String
    public let artistID: Int64
    public let artistName: String
    public let sourceURL: URL
    public let key: String
    public let capo: Int

    public init(
        storedSongID: Int64?,
        title: String,
        artistID: Int64,
        artistName: String,
        sourceURL: URL,
        key: String = "",
        capo: Int = 0
    ) {
        self.storedSongID = storedSongID
        self.title = title
        self.artistID = artistID
        self.artistName = artistName
        self.sourceURL = sourceURL
        self.key = key
        self.capo = capo
    }

    public var isDownloaded: Bool { storedSongID != nil }
}

/// One consistent read of the lists the library screens show.
public struct LibrarySnapshot: Sendable, Equatable {
    public var recentSongs: [StoredSongSummary]
    public var artists: [StoredArtist]
    public var recentArtists: [StoredArtist]
    public var playlists: [StoredPlaylist]
    public var favoriteSongs: [StoredSongSummary]
    public var favoriteSongIDs: Set<Int64>
    public var bookmarkedSongIDs: Set<Int64>

    public init(
        recentSongs: [StoredSongSummary],
        artists: [StoredArtist],
        recentArtists: [StoredArtist],
        playlists: [StoredPlaylist],
        favoriteSongs: [StoredSongSummary],
        favoriteSongIDs: Set<Int64>,
        bookmarkedSongIDs: Set<Int64>
    ) {
        self.recentSongs = recentSongs
        self.artists = artists
        self.recentArtists = recentArtists
        self.playlists = playlists
        self.favoriteSongs = favoriteSongs
        self.favoriteSongIDs = favoriteSongIDs
        self.bookmarkedSongIDs = bookmarkedSongIDs
    }
}

public struct LibrarySearchResults: Sendable {
    public let artists: [StoredArtist]
    public let songs: [LibrarySearchSong]

    public init(artists: [StoredArtist], songs: [LibrarySearchSong]) {
        self.artists = artists
        self.songs = songs
    }

    public var isEmpty: Bool {
        artists.isEmpty && songs.isEmpty
    }
}
