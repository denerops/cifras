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
    public let songCount: Int
    public let imageURL: URL?

    public init(id: Int64, name: String, songCount: Int, imageURL: URL? = nil) {
        self.id = id
        self.name = name
        self.songCount = songCount
        self.imageURL = imageURL
    }
}

public struct LibrarySearchResults: Sendable {
    public let artists: [StoredArtist]
    public let songs: [StoredSongSummary]

    public init(artists: [StoredArtist], songs: [StoredSongSummary]) {
        self.artists = artists
        self.songs = songs
    }

    public var isEmpty: Bool {
        artists.isEmpty && songs.isEmpty
    }
}
