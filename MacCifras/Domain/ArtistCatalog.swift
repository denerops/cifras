import Foundation

public struct ArtistCatalogEntry: Hashable, Sendable {
    public let title: String
    public let sourceURL: URL
    public let sortIndex: Int
    /// Position on the artist profile \"Mais exibidas\" list (`nil` when not featured).
    public let featuredRank: Int?
    public let hitsWeek: Int?

    public init(
        title: String,
        sourceURL: URL,
        sortIndex: Int,
        featuredRank: Int? = nil,
        hitsWeek: Int? = nil
    ) {
        self.title = title
        self.sourceURL = sourceURL
        self.sortIndex = sortIndex
        self.featuredRank = featuredRank
        self.hitsWeek = hitsWeek
    }
}

/// Weekly hits entry from `/{slug}/` (artist profile).
public struct ArtistFeaturedSong: Hashable, Sendable {
    public let title: String
    public let sourceURL: URL
    public let hitsWeek: Int

    public init(title: String, sourceURL: URL, hitsWeek: Int) {
        self.title = title
        self.sourceURL = sourceURL
        self.hitsWeek = hitsWeek
    }
}

/// Merged catalog stub + optional locally downloaded song.
public struct ArtistSongListItem: Identifiable, Hashable, Sendable {
    public var id: String { sourceURL.absoluteString }

    public let title: String
    public let sourceURL: URL
    public let storedSongID: Int64?
    public let key: String
    public let capo: Int
    public let isDownloaded: Bool
    public let featuredRank: Int?
    public let hitsWeek: Int?

    public init(
        title: String,
        sourceURL: URL,
        storedSongID: Int64?,
        key: String = "",
        capo: Int = 0,
        isDownloaded: Bool,
        featuredRank: Int? = nil,
        hitsWeek: Int? = nil
    ) {
        self.title = title
        self.sourceURL = sourceURL
        self.storedSongID = storedSongID
        self.key = key
        self.capo = capo
        self.isDownloaded = isDownloaded
        self.featuredRank = featuredRank
        self.hitsWeek = hitsWeek
    }
}
