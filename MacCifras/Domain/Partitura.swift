import Foundation

/// Spelled pitch. Octave follows scientific pitch: C4 is middle C.
public struct SpelledPitch: Equatable, Hashable, Sendable {
    public enum Step: Int, CaseIterable, Sendable {
        case c, d, e, f, g, a, b
    }

    public var step: Step
    public var alter: Int
    public var octave: Int

    public init(step: Step, alter: Int = 0, octave: Int) {
        self.step = step
        self.alter = alter
        self.octave = octave
    }

    /// Diatonic steps above C0. E4 is two steps above C4.
    public var diatonic: Int {
        octave * 7 + step.rawValue
    }

    /// MIDI note number. C4 is 60.
    public var midi: Int {
        let semitoneFromC = [0, 2, 4, 5, 7, 9, 11][step.rawValue]
        return (octave + 1) * 12 + semitoneFromC + alter
    }

    /// Spells `midi` in the key given by circle-of-fifths `fifths` (−7...7).
    /// Prefers the accidental already in the signature.
    public static func spelled(_ midi: Int, fifths: Int) -> SpelledPitch {
        let pitchClass = Self.normalized(midi)
        let stepSemitone = [0, 2, 4, 5, 7, 9, 11]
        var best: (pitch: SpelledPitch, score: Int)?
        for step in 0..<7 {
            let signature = signatureAlter(step: step, fifths: fifths)
            for alter in -1...1 {
                let base = stepSemitone[step] + alter
                guard Self.normalized(base) == pitchClass else { continue }
                guard let octave = octave(midi: midi, base: base) else { continue }
                let pitch = SpelledPitch(
                    step: Step(rawValue: step)!,
                    alter: alter,
                    octave: octave
                )
                let score = abs(alter - signature) * 10 + abs(alter)
                if best == nil || score < best!.score {
                    best = (pitch, score)
                }
            }
        }
        return best?.pitch ?? SpelledPitch(step: .c, octave: 4)
    }

    /// New signature after moving the tonic by `semitones`. Ties (F♯/G♭) follow the direction of the shift.
    public static func transposedFifths(_ fifths: Int, by semitones: Int) -> Int {
        let shift = semitones % 12
        let tonic = normalized(fifths * 7 + shift)
        let candidates = (-7...7).filter { normalized($0 * 7) == tonic }
        return candidates.min { lhs, rhs in
            if abs(lhs) != abs(rhs) { return abs(lhs) < abs(rhs) }
            if shift > 0 || (shift == 0 && fifths > 0) { return lhs > rhs }
            if shift < 0 || fifths < 0 { return lhs < rhs }
            return lhs > rhs
        } ?? 0
    }

    public static func signatureAlter(step: Int, fifths: Int) -> Int {
        let sharpOrder = [3, 0, 4, 1, 5, 2, 6] // F C G D A E B
        let flatOrder = [6, 2, 5, 1, 4, 0, 3] // B E A D G C F
        if fifths > 0, sharpOrder.prefix(min(fifths, 7)).contains(step) { return 1 }
        if fifths < 0, flatOrder.prefix(min(-fifths, 7)).contains(step) { return -1 }
        return 0
    }

    private static func normalized(_ value: Int) -> Int {
        ((value % 12) + 12) % 12
    }

    private static func octave(midi: Int, base: Int) -> Int? {
        for octave in -1...9 where (octave + 1) * 12 + base == midi {
            return octave
        }
        return nil
    }
}

public enum Clef: Equatable, Hashable, Sendable {
    case treble
    case bass

    /// Diatonic position of the bottom staff line.
    public var bottomLineDiatonic: Int {
        switch self {
        case .treble: return 4 * 7 + SpelledPitch.Step.e.rawValue // E4
        case .bass: return 2 * 7 + SpelledPitch.Step.g.rawValue // G2
        }
    }
}

/// Duration as a fraction of a quarter note. A quarter is `1/1`, an eighth is `1/2`.
public struct NoteLength: Equatable, Hashable, Sendable {
    public var quarters: Int
    public var divisor: Int

    public init(quarters: Int, divisor: Int = 1) {
        precondition(divisor > 0)
        self.quarters = quarters
        self.divisor = divisor
    }

    public static let whole = NoteLength(quarters: 4)
    public static let half = NoteLength(quarters: 2)
    public static let quarter = NoteLength(quarters: 1)
    public static let eighth = NoteLength(quarters: 1, divisor: 2)
    public static let sixteenth = NoteLength(quarters: 1, divisor: 4)

    public var inQuarters: Double { Double(quarters) / Double(divisor) }

    /// Half notes and longer are open noteheads.
    public var isFilled: Bool { inQuarters < 2 }

    public var hasStem: Bool { inQuarters < 4 }

    /// Augmentation dots. A dotted quarter is `3/2`; tuplets are left undotted.
    public var dotCount: Int {
        func binary(_ value: Int) -> Bool { value > 0 && value & (value - 1) == 0 }
        guard binary(divisor) else { return 0 }
        if quarters % 3 == 0, binary(quarters / 3) { return 1 }
        if quarters % 7 == 0, binary(quarters / 7) { return 2 }
        return 0
    }

    /// Flags on an unbeamed stem. Eighths have one, sixteenths two.
    public var flagCount: Int {
        guard inQuarters < 1 else { return 0 }
        var count = 0
        var value = inQuarters
        while value < 1, count < 4 {
            value *= 2
            count += 1
        }
        return count
    }
}

public struct TimeSignature: Equatable, Hashable, Sendable {
    public var beats: Int
    public var beatValue: Int

    public init(beats: Int, beatValue: Int) {
        self.beats = beats
        self.beatValue = beatValue
    }

    public static let common = TimeSignature(beats: 4, beatValue: 4)

    /// Length of one beat in quarter notes. 6/8 groups as a dotted quarter.
    public var beatInQuarters: Double {
        if beatValue == 8, beats.isMultiple(of: 3) { return 1.5 }
        return 4.0 / Double(beatValue)
    }
}

/// One rhythmic event. No pitches means a rest.
public struct PartituraEvent: Equatable, Hashable, Sendable {
    public var pitches: [SpelledPitch]
    public var length: NoteLength

    public init(pitches: [SpelledPitch], length: NoteLength) {
        self.pitches = pitches
        self.length = length
    }

    public static func rest(_ length: NoteLength) -> PartituraEvent {
        PartituraEvent(pitches: [], length: length)
    }

    public static func note(_ pitch: SpelledPitch, _ length: NoteLength) -> PartituraEvent {
        PartituraEvent(pitches: [pitch], length: length)
    }

    public var isRest: Bool { pitches.isEmpty }
}

public struct PartituraMeasure: Equatable, Hashable, Sendable {
    /// Nil keeps the previous measure's signature.
    public var fifths: Int?
    public var time: TimeSignature?
    public var events: [PartituraEvent]

    public init(fifths: Int? = nil, time: TimeSignature? = nil, events: [PartituraEvent]) {
        self.fifths = fifths
        self.time = time
        self.events = events
    }
}

public struct PartituraStaff: Equatable, Hashable, Sendable {
    public var clef: Clef
    public var measures: [PartituraMeasure]

    public init(clef: Clef, measures: [PartituraMeasure]) {
        self.clef = clef
        self.measures = measures
    }
}

public struct PartituraPart: Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var staves: [PartituraStaff]

    public init(id: String, name: String, staves: [PartituraStaff]) {
        self.id = id
        self.name = name
        self.staves = staves
    }
}

/// Engraved score. Independent of the cifra text.
public struct Partitura: Equatable, Hashable, Sendable {
    public var title: String
    public var parts: [PartituraPart]
    /// Beats per minute written in the file, when it has one.
    public var tempo: Int?

    public init(title: String, parts: [PartituraPart], tempo: Int? = nil) {
        self.title = title
        self.parts = parts
        self.tempo = tempo
    }

    /// Shifts every pitch by `semitones` and respells it in the new key.
    public func transposed(by semitones: Int) -> Partitura {
        guard semitones != 0 else { return self }
        var copy = self
        copy.parts = parts.map { part in
            var part = part
            part.staves = part.staves.map { staff in
                var staff = staff
                var runningFifths = 0
                staff.measures = staff.measures.map { measure in
                    var measure = measure
                    if let fifths = measure.fifths {
                        runningFifths = fifths
                    }
                    let nextFifths = SpelledPitch.transposedFifths(runningFifths, by: semitones)
                    if measure.fifths != nil {
                        measure.fifths = nextFifths
                    }
                    measure.events = measure.events.map { event in
                        var event = event
                        event.pitches = event.pitches.map { pitch in
                            SpelledPitch.spelled(pitch.midi + semitones, fifths: nextFifths)
                        }
                        return event
                    }
                    return measure
                }
                return staff
            }
            return part
        }
        return copy
    }
}
