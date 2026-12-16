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

/// Reader controls shared by every cifra: instrument, visibility, layout, and metronome.
/// Transpose stays on `ReaderSongPrefs`.
public enum GlobalReaderSettings {
    public static let hideTablatureKey = "hideTablature"
    public static let hideChordsKey = "hideChords"
    public static let hideChordDiagramsKey = "hideChordDiagrams"
    public static let metronomeBeatsKey = "metronomeBeatsPerMeasure"
    public static let instrumentKey = "readerInstrument"
    public static let fontSizeKey = "readerFontSize"
    public static let columnCountKey = "readerColumnCount"
    public static let scrollModeKey = "readerScrollMode"
    public static let scrollSpeedKey = "readerScrollSpeed"
    public static let metronomeBPMKey = "readerMetronomeBPM"

    public static let defaultFontSize = 15.0
    public static let defaultColumnCount = 2
    public static let defaultScrollSpeed = 1.0
    public static let defaultMetronomeBPM = 90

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

    /// Last instrument the user picked. Applied to every cifra that includes it.
    public static var instrument: InstrumentKind {
        get {
            guard UserDefaults.standard.object(forKey: instrumentKey) != nil else { return .guitar }
            let raw = UserDefaults.standard.integer(forKey: instrumentKey)
            return InstrumentKind(rawValue: raw) ?? .guitar
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: instrumentKey) }
    }

    /// Saved instrument when the cifra has it; otherwise the cifra's first instrument.
    /// Does not change the saved value, so the choice returns on the next cifra that supports it.
    public static func instrument(available: [InstrumentKind]) -> InstrumentKind {
        resolvedInstrument(saved: instrument, available: available)
    }

    static func resolvedInstrument(
        saved: InstrumentKind,
        available: [InstrumentKind]
    ) -> InstrumentKind {
        if available.contains(saved) { return saved }
        return available.first ?? saved
    }

    public static var fontSize: Double {
        get {
            guard UserDefaults.standard.object(forKey: fontSizeKey) != nil else { return defaultFontSize }
            return min(28, max(11, UserDefaults.standard.double(forKey: fontSizeKey)))
        }
        set { UserDefaults.standard.set(min(28, max(11, newValue)), forKey: fontSizeKey) }
    }

    public static var columnCount: Int {
        get {
            guard UserDefaults.standard.object(forKey: columnCountKey) != nil else { return defaultColumnCount }
            return min(3, max(1, UserDefaults.standard.integer(forKey: columnCountKey)))
        }
        set { UserDefaults.standard.set(min(3, max(1, newValue)), forKey: columnCountKey) }
    }

    public static var scrollMode: ReaderScrollMode {
        get {
            guard let raw = UserDefaults.standard.string(forKey: scrollModeKey) else { return .pages }
            return ReaderScrollMode(rawValue: raw) ?? .pages
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: scrollModeKey) }
    }

    public static var scrollSpeed: Double {
        get {
            guard UserDefaults.standard.object(forKey: scrollSpeedKey) != nil else { return defaultScrollSpeed }
            return min(3, max(0.4, UserDefaults.standard.double(forKey: scrollSpeedKey)))
        }
        set { UserDefaults.standard.set(min(3, max(0.4, newValue)), forKey: scrollSpeedKey) }
    }

    public static var metronomeBPM: Int {
        get {
            guard UserDefaults.standard.object(forKey: metronomeBPMKey) != nil else { return defaultMetronomeBPM }
            return min(240, max(40, UserDefaults.standard.integer(forKey: metronomeBPMKey)))
        }
        set { UserDefaults.standard.set(min(240, max(40, newValue)), forKey: metronomeBPMKey) }
    }
}

/// Per-song key change. Instrument, visibility, layout, and metronome are `GlobalReaderSettings`.
/// The extra fields stay so existing `song_prefs` rows keep loading.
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
