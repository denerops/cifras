import Foundation

public struct ArtistCatalogEntry: Hashable, Sendable {
    public let title: String
    public let sourceURL: URL
    public let sortIndex: Int

    public init(title: String, sourceURL: URL, sortIndex: Int) {
        self.title = title
        self.sourceURL = sourceURL
        self.sortIndex = sortIndex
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

    public init(
        title: String,
        sourceURL: URL,
        storedSongID: Int64?,
        key: String = "",
        capo: Int = 0,
        isDownloaded: Bool
    ) {
        self.title = title
        self.sourceURL = sourceURL
        self.storedSongID = storedSongID
        self.key = key
        self.capo = capo
        self.isDownloaded = isDownloaded
    }
}
