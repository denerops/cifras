import Foundation

/// Resolved chord label + shape lookup for reader badges.
public struct ChordBadgeModel: Equatable, Sendable {
    public let displayName: String
    public let chord: Chord?
    public let instrument: InstrumentKind
    public let transposeSemitones: Int
    public let capo: Int

    public init(
        displayName: String,
        chord: Chord?,
        instrument: InstrumentKind,
        transposeSemitones: Int = 0,
        capo: Int = 0
    ) {
        self.displayName = displayName
        self.chord = chord
        self.instrument = instrument
        self.transposeSemitones = transposeSemitones
        self.capo = capo
    }
}

public enum ChordPresentation {
    public static func resolve(
        bodyName: String,
        transposeSemitones: Int,
        song: SongDocument,
        instrument: InstrumentKind
    ) -> ChordBadgeModel {
        ChordBadgeModel(
            displayName: Transpose.chord(bodyName, by: transposeSemitones),
            chord: song.chord(named: bodyName),
            instrument: instrument,
            transposeSemitones: transposeSemitones,
            capo: song.capo
        )
    }

    /// Chord names in the order they first appear in the song body.
    /// Later repeats are skipped. Tablature markers are not a separate appearance.
    public static func namesInAppearanceOrder(tokens: [CifraToken]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for token in tokens {
            guard case .chord(let name) = token.kind else { continue }
            guard !name.isEmpty, seen.insert(name).inserted else { continue }
            ordered.append(name)
        }
        return ordered
    }
}
