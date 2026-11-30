import Foundation

public enum ReaderContentMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case full
    case lyricsOnly
    case chordsOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .full: return "Completa"
        case .lyricsOnly: return "Só letra"
        case .chordsOnly: return "Só acordes"
        }
    }
}

public enum ReaderScrollMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case pages
    case continuous

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pages: return "Páginas"
        case .continuous: return "Scroll"
        }
    }
}

/// App-wide reader settings that are not remembered per song.
public enum GlobalReaderSettings {
    public static let hideTablatureKey = "hideTablature"
    public static let hideChordsKey = "hideChords"
    public static let hideChordDiagramsKey = "hideChordDiagrams"
    public static let metronomeBeatsKey = "metronomeBeatsPerMeasure"

    public static var hideTablature: Bool {
        get { UserDefaults.standard.bool(forKey: hideTablatureKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideTablatureKey) }
    }

    public static var hideChords: Bool {
        get { UserDefaults.standard.bool(forKey: hideChordsKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideChordsKey) }
    }

    /// When false, the reader shows every chord diagram beside the cifra.
    public static var hideChordDiagrams: Bool {
        get { UserDefaults.standard.bool(forKey: hideChordDiagramsKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideChordDiagramsKey) }
    }

    public static var metronomeBeatsPerMeasure: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: metronomeBeatsKey)
            return stored == 0 ? MetronomeMeter.defaultBeats : MetronomeMeter.clamped(stored)
        }
        set {
            UserDefaults.standard.set(MetronomeMeter.clamped(newValue), forKey: metronomeBeatsKey)
        }
    }
}

public struct ReaderSongPrefs: Hashable, Sendable {
    public var songID: Int64
    public var transpose: Int
    public var columnCount: Int
    public var fontSize: Double
    public var instrument: InstrumentKind
    /// Kept for SQLite compatibility; visibility is global (`GlobalReaderSettings`).
    public var hideTablature: Bool
    public var contentMode: ReaderContentMode
    public var scrollMode: ReaderScrollMode
    public var scrollSpeed: Double
    public var metronomeBPM: Int

    public init(
        songID: Int64,
        transpose: Int = 0,
        columnCount: Int = 2,
        fontSize: Double = 15,
        instrument: InstrumentKind = .guitar,
        hideTablature: Bool = false,
        contentMode: ReaderContentMode = .full,
        scrollMode: ReaderScrollMode = .pages,
        scrollSpeed: Double = 1.0,
        metronomeBPM: Int = 90
    ) {
        self.songID = songID
        self.transpose = transpose
        self.columnCount = columnCount
        self.fontSize = fontSize
        self.instrument = instrument
        self.hideTablature = hideTablature
        self.contentMode = contentMode
        self.scrollMode = scrollMode
        self.scrollSpeed = scrollSpeed
        self.metronomeBPM = metronomeBPM
    }

    public static func defaults(songID: Int64, preferredInstrument: InstrumentKind) -> ReaderSongPrefs {
        ReaderSongPrefs(songID: songID, instrument: preferredInstrument)
    }
}
