import Foundation
import Observation

/// Session-wide voicing index so every badge of the same chord (same `shapeName` + instrument)
/// shows the same diagram, matching Cifra Club’s “vary shape” control.
@MainActor
@Observable
public final class ChordShapeSelection {
    private var indices: [String: Int] = [:]

    public init() {}

    public func reset() {
        indices.removeAll()
    }

    public func index(shapeName: String, instrument: InstrumentKind) -> Int {
        indices[Self.key(shapeName: shapeName, instrument: instrument), default: 0]
    }

    public func cycle(shapeName: String, instrument: InstrumentKind, count: Int, delta: Int) {
        guard count > 0 else { return }
        let key = Self.key(shapeName: shapeName, instrument: instrument)
        let current = indices[key, default: 0]
        indices[key] = Chord.wrappingShapeIndex(current + delta, count: count)
    }

    public static func key(shapeName: String, instrument: InstrumentKind) -> String {
        "\(instrument.rawValue)|\(shapeName)"
    }
}
