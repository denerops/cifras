import Foundation

public struct CifraToken: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case text(String)
        case chord(String)
        case lineBreak
        /// Plain text that came from a `<span class="tablatura">` block.
        case tablatureText(String)
        /// Chord marker inside a tablature block.
        case tablatureChord(String)
    }

    public let kind: Kind

    public init(kind: Kind) {
        self.kind = kind
    }

    public var isTablature: Bool {
        switch kind {
        case .tablatureText, .tablatureChord: return true
        default: return false
        }
    }
}

public struct SongDocument: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let artist: String
    public let key: String
    public let capo: Int
    public let tuning: String
    public let sourceURL: URL
    /// Tokens of the cifra body with chord markers separated.
    public let tokens: [CifraToken]
    public let chords: [Chord]

    public init(
        id: String,
        title: String,
        artist: String,
        key: String,
        capo: Int,
        tuning: String,
        sourceURL: URL,
        tokens: [CifraToken],
        chords: [Chord]
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.key = key
        self.capo = capo
        self.tuning = tuning
        self.sourceURL = sourceURL
        self.tokens = tokens
        self.chords = chords
    }

    public var availableInstruments: [InstrumentKind] {
        let types = Set(chords.flatMap { $0.shapes.map(\.instrument) })
            .filter { $0 != .unknown }
        let ordered: [InstrumentKind] = [.guitar, .cavaquinho, .ukulele, .keyboard]
        return ordered.filter { types.contains($0) }
    }

    public func chord(named name: String) -> Chord? {
        chords.first { $0.displayName == name || $0.shapeName == name }
    }
}
