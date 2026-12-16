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
        let displayed = Transpose.chord(bodyName, by: transposeSemitones)
        return ChordBadgeModel(
            displayName: GlobalReaderSettings.simplifyChords
                ? Transpose.simplified(displayed)
                : displayed,
            chord: song.chord(named: bodyName),
            instrument: instrument,
            transposeSemitones: transposeSemitones,
            capo: song.capo
        )
    }

    /// Every chord name in the order it appears in the song body, including repeats.
    /// Tablature markers are skipped; they restate chords already written in the cifra.
    public static func namesInAppearanceOrder(tokens: [CifraToken]) -> [String] {
        var ordered: [String] = []
        for token in tokens {
            guard case .chord(let name) = token.kind, !name.isEmpty else { continue }
            ordered.append(name)
        }
        return ordered
    }
}
