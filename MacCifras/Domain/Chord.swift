import Foundation

public enum InstrumentKind: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case guitar = 1
    case keyboard = 9
    case ukulele = 10
    case cavaquinho = 12
    case unknown = 13

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .guitar: return "Violão / Guitarra"
        case .cavaquinho: return "Cavaco"
        case .keyboard: return "Teclado"
        case .ukulele: return "Ukulele"
        case .unknown: return "Outro"
        }
    }

    public var systemImage: String {
        switch self {
        case .guitar: return "guitars"
        case .keyboard: return "pianokeys"
        case .ukulele: return "u.circle"
        case .cavaquinho: return "c.circle"
        case .unknown: return "music.note"
        }
    }

    public var stringCount: Int {
        switch self {
        case .guitar: return 6
        case .cavaquinho, .ukulele: return 4
        case .keyboard, .unknown: return 0
        }
    }

    public static func from(instrumentType: Int) -> InstrumentKind {
        InstrumentKind(rawValue: instrumentType) ?? .unknown
    }
}

public struct ChordShape: Hashable, Sendable {
    public let instrumentType: Int
    public let tuning: String
    /// Guitar/ukulele/cavaco: fret tokens ("X", "0", "2") low→high.
    /// Keyboard: pitch classes 1…12 (C=1 … B=12) as decimal strings.
    public let frets: [String]

    public init(instrumentType: Int, tuning: String, frets: [String]) {
        self.instrumentType = instrumentType
        self.tuning = tuning
        self.frets = frets
    }

    public var instrument: InstrumentKind {
        InstrumentKind.from(instrumentType: instrumentType)
    }
}

public struct Chord: Identifiable, Hashable, Sendable {
    public let id: String
    /// Display name as it appears in the cifra body (e.g. A7(4)).
    public let displayName: String
    /// Canonical name used for shape lookup (often transposed relative to display).
    public let shapeName: String
    public let shapes: [ChordShape]

    public init(displayName: String, shapeName: String, shapes: [ChordShape]) {
        self.id = displayName + "|" + shapeName
        self.displayName = displayName
        self.shapeName = shapeName
        self.shapes = shapes
    }

    public func preferredShape(for instrument: InstrumentKind) -> ChordShape? {
        if let first = shapes(for: instrument).first { return first }
        return shapes.first(where: { !$0.frets.isEmpty })
    }

    /// Non-empty voicings for this instrument only. Does not fall back to other instruments.
    public func shapes(for instrument: InstrumentKind) -> [ChordShape] {
        shapes.filter { $0.instrument == instrument && !$0.frets.isEmpty }
    }

    /// Indexed voicing for `instrument`, wrapping around. Falls back to `preferredShape` only
    /// when this instrument has no shapes of its own.
    public func shape(for instrument: InstrumentKind, index: Int) -> ChordShape? {
        let list = shapes(for: instrument)
        if list.isEmpty {
            return preferredShape(for: instrument)
        }
        return list[Self.wrappingShapeIndex(index, count: list.count)]
    }

    public static func wrappingShapeIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index % count) + count) % count
    }
}
