import Foundation

/// Time signature numerator for the metronome (beats in each measure).
public enum MetronomeMeter: Sendable {
    public static let minBeats = 1
    public static let maxBeats = 8
    public static let defaultBeats = 4

    public static func clamped(_ value: Int) -> Int {
        min(maxBeats, max(minBeats, value))
    }

    /// Advances 1...beatsPerMeasure, wrapping after the last beat. `current` 0 (stopped) → 1.
    public static func nextBeat(after current: Int, beatsPerMeasure: Int) -> Int {
        let beats = clamped(beatsPerMeasure)
        if current < 1 || current >= beats { return 1 }
        return current + 1
    }

    public static func isDownbeat(_ beat: Int) -> Bool {
        beat == 1
    }
}
