import Foundation

/// Resolved chord label + shape lookup for reader badges.
public struct ChordBadgeModel: Equatable, Sendable {
    public let displayName: String
    public let chord: Chord?
    public let instrument: InstrumentKind

    public init(displayName: String, chord: Chord?, instrument: InstrumentKind) {
        self.displayName = displayName
        self.chord = chord
        self.instrument = instrument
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
            instrument: instrument
        )
    }
}
