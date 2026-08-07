import Foundation

/// Progress of a background “download all songs for this artist” job.
public struct ArtistDownloadProgress: Equatable, Sendable, Identifiable {
    public var id: Int64 { artistID }

    public let artistID: Int64
    public let artistName: String
    public let completed: Int
    public let total: Int

    public init(artistID: Int64, artistName: String, completed: Int, total: Int) {
        self.artistID = artistID
        self.artistName = artistName
        self.completed = completed
        self.total = total
    }

    public var fractionComplete: Double {
        guard total > 0 else { return 1 }
        return min(1, Double(completed) / Double(total))
    }

    public var countText: String {
        "\(completed)/\(total)"
    }

    public var statusText: String {
        "Baixando \(artistName): \(countText)"
    }

    /// Combined ring for the toolbar when several artists are downloading.
    public static func aggregate(of items: [ArtistDownloadProgress]) -> ArtistDownloadProgress? {
        guard !items.isEmpty else { return nil }
        if items.count == 1 { return items[0] }
        let completed = items.reduce(0) { $0 + $1.completed }
        let total = items.reduce(0) { $0 + $1.total }
        return ArtistDownloadProgress(
            artistID: -1,
            artistName: "\(items.count) artistas",
            completed: completed,
            total: total
        )
    }
}
