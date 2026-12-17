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

    /// Sample position of `beatIndex` on a fixed grid.
    /// Rounding is applied to the whole index, so a long run stays on tempo.
    public static func sampleTime(
        origin: Int64,
        beatIndex: Int,
        sampleRate: Double,
        bpm: Int
    ) -> Int64 {
        guard beatIndex > 0, bpm > 0, sampleRate > 0 else { return origin }
        let frames = Double(beatIndex) * sampleRate * 60.0 / Double(bpm)
        return origin + Int64(frames.rounded())
    }
}
