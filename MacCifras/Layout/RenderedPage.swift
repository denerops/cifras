import Foundation

public enum RenderedChunk: Equatable, Sendable {
    case plain([CifraToken])
    case tablature([[CifraToken]])
}

public struct RenderedColumn: Equatable, Sendable {
    public var chunks: [RenderedChunk]

    public init(chunks: [RenderedChunk]) {
        self.chunks = chunks
    }
}

public struct RenderedPage: Equatable, Sendable {
    public var columns: [RenderedColumn]

    public init(columns: [RenderedColumn]) {
        self.columns = columns
    }
}
