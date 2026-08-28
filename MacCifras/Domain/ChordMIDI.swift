import Foundation

/// Maps a Cifra Club chord shape to MIDI note numbers the same way their web player does.
public enum ChordMIDI: Sendable {
    private static let octaveStarts = [0, 12, 24, 36, 48, 60, 72, 84, 96, 108, 120]

    /// Starting octave index into `octaveStarts` (Cifra Club `l`).
    private static func startOctaveIndex(for instrument: InstrumentKind) -> Int {
        switch instrument {
        case .guitar: return 3
        case .ukulele: return 4
        case .cavaquinho: return 5
        case .keyboard, .unknown: return 4
        }
    }

    /// Open-string pitch classes, low → high (C=0 … B=11).
    private static func openPitchClasses(for instrument: InstrumentKind) -> [Int] {
        switch instrument {
        case .guitar: return [4, 9, 2, 7, 11, 4] // E A D G B E
        case .cavaquinho: return [2, 7, 11, 2] // D G B D
        case .ukulele: return [7, 0, 4, 9] // G C E A
        case .keyboard, .unknown: return []
        }
    }

    /// Cifra Club sample bank id (`f9`). Cavaco reuses the guitar bank.
    public static func sampleBank(for instrument: InstrumentKind) -> Int {
        switch instrument {
        case .keyboard: return 0
        case .guitar, .cavaquinho, .unknown: return 1
        case .ukulele: return 3
        }
    }

    public static func midiNotes(
        shape: ChordShape,
        instrument: InstrumentKind,
        transposeSemitones: Int = 0,
        capo: Int = 0
    ) -> [Int] {
        let kind = shape.instrument == .unknown ? instrument : shape.instrument
        let extra = capo + transposeSemitones
        if kind == .keyboard {
            return keyboardNotes(tokens: shape.frets, extraSemitones: extra)
        }
        return stringNotes(tokens: shape.frets, instrument: kind, extraSemitones: extra)
    }

    private static func stringNotes(
        tokens: [String],
        instrument: InstrumentKind,
        extraSemitones: Int
    ) -> [Int] {
        let opens = openPitchClasses(for: instrument)
        guard !opens.isEmpty else { return [] }

        var octaveIndex = startOctaveIndex(for: instrument)
        var previousOpen = 0
        var history: [Int] = []
        var sounding: [Int] = []

        for (index, token) in tokens.enumerated() {
            guard index < opens.count else { break }
            let pitchClass = opens[index]
            var openMidi = midi(octaveIndex: octaveIndex, pitchClass: pitchClass)

            if previousOpen > openMidi {
                var bumped = false
                for i in stride(from: history.count - 1, through: 0, by: -1) {
                    if openMidi != 0, history[i] % openMidi == 0 {
                        if history[history.count - 1] > history[i] {
                            var cursor = openMidi
                            while cursor < history[history.count - 1] {
                                octaveIndex += 1
                                cursor += 12
                                bumped = true
                            }
                        } else {
                            octaveIndex += 1
                            bumped = true
                        }
                        break
                    }
                }
                if !bumped {
                    octaveIndex += 1
                }
                openMidi = midi(octaveIndex: octaveIndex, pitchClass: pitchClass)
            }

            previousOpen = openMidi
            let upper = token.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let isMuted = upper == "X"
            let fret = Int(upper.replacingOccurrences(of: "P", with: "")) ?? 0
            let note = fret + openMidi + extraSemitones
            history.append(note)
            if !isMuted, (0...127).contains(note) {
                sounding.append(note)
            }
        }

        return sounding
    }

    private static func keyboardNotes(tokens: [String], extraSemitones: Int) -> [Int] {
        var octaveIndex = startOctaveIndex(for: .keyboard)
        var previous = 0
        var notes: [Int] = []

        for token in tokens {
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let pitch = Int(trimmed), (1...12).contains(pitch) else { continue }
            let pitchClass = pitch - 1
            var note = midi(octaveIndex: octaveIndex, pitchClass: pitchClass)

            if previous > note {
                var bumped = false
                for i in stride(from: notes.count - 1, through: 0, by: -1) {
                    if note != 0, notes[i] % note == 0 {
                        if notes[notes.count - 1] > notes[i] {
                            var cursor = note
                            while cursor < notes[notes.count - 1] {
                                octaveIndex += 1
                                cursor += 12
                                bumped = true
                            }
                        } else {
                            octaveIndex += 1
                            bumped = true
                        }
                        break
                    }
                }
                if !bumped {
                    octaveIndex += 1
                }
                note = midi(octaveIndex: octaveIndex, pitchClass: pitchClass)
            }

            previous = note
            let transposed = note + extraSemitones
            if (0...127).contains(transposed) {
                notes.append(transposed)
            }
        }

        return notes
    }

    private static func midi(octaveIndex: Int, pitchClass: Int) -> Int {
        let clamped = min(max(octaveIndex, 0), octaveStarts.count - 1)
        return octaveStarts[clamped] + pitchClass
    }
}
