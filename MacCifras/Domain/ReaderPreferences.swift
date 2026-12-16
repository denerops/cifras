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
    public static let simplifyChordsKey = "simplifyChords"

    public static let defaultFontSize = 15.0
    public static let defaultColumnCount = 2
    public static let defaultScrollSpeed = 1.0
    public static let defaultMetronomeBPM = 90

    public static var hideTablature: Bool {
        get { UserDefaults.standard.bool(forKey: hideTablatureKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: hideTablatureKey)
            PreferencesCloudSync.shared.push(key: hideTablatureKey, value: newValue)
        }
    }

    public static var hideChords: Bool {
        get { UserDefaults.standard.bool(forKey: hideChordsKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: hideChordsKey)
            PreferencesCloudSync.shared.push(key: hideChordsKey, value: newValue)
        }
    }

    /// When false, the reader shows every chord diagram beside the cifra.
    public static var hideChordDiagrams: Bool {
        get { UserDefaults.standard.bool(forKey: hideChordDiagramsKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: hideChordDiagramsKey)
            PreferencesCloudSync.shared.push(key: hideChordDiagramsKey, value: newValue)
        }
    }

    public static var metronomeBeatsPerMeasure: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: metronomeBeatsKey)
            return stored == 0 ? MetronomeMeter.defaultBeats : MetronomeMeter.clamped(stored)
        }
        set {
            let clamped = MetronomeMeter.clamped(newValue)
            UserDefaults.standard.set(clamped, forKey: metronomeBeatsKey)
            PreferencesCloudSync.shared.push(key: metronomeBeatsKey, value: clamped)
        }
    }

    /// Show plain triads instead of extended chord symbols (beginner mode).
    public static var simplifyChords: Bool {
        get { UserDefaults.standard.bool(forKey: simplifyChordsKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: simplifyChordsKey)
            PreferencesCloudSync.shared.push(key: simplifyChordsKey, value: newValue)
        }
    }

    /// Last instrument the user picked. Applied to every cifra that includes it.
    public static var instrument: InstrumentKind {
        get {
            guard UserDefaults.standard.object(forKey: instrumentKey) != nil else { return .guitar }
            let raw = UserDefaults.standard.integer(forKey: instrumentKey)
            return InstrumentKind(rawValue: raw) ?? .guitar
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: instrumentKey)
            PreferencesCloudSync.shared.push(key: instrumentKey, value: newValue.rawValue)
        }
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
        set {
            let clamped = min(28, max(11, newValue))
            UserDefaults.standard.set(clamped, forKey: fontSizeKey)
            PreferencesCloudSync.shared.push(key: fontSizeKey, value: clamped)
        }
    }

    public static var columnCount: Int {
        get {
            guard UserDefaults.standard.object(forKey: columnCountKey) != nil else { return defaultColumnCount }
            return min(3, max(1, UserDefaults.standard.integer(forKey: columnCountKey)))
        }
        set {
            let clamped = min(3, max(1, newValue))
            UserDefaults.standard.set(clamped, forKey: columnCountKey)
            PreferencesCloudSync.shared.push(key: columnCountKey, value: clamped)
        }
    }

    public static var scrollMode: ReaderScrollMode {
        get {
            guard let raw = UserDefaults.standard.string(forKey: scrollModeKey) else { return .pages }
            return ReaderScrollMode(rawValue: raw) ?? .pages
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: scrollModeKey)
            PreferencesCloudSync.shared.push(key: scrollModeKey, value: newValue.rawValue)
        }
    }

    public static var scrollSpeed: Double {
        get {
            guard UserDefaults.standard.object(forKey: scrollSpeedKey) != nil else { return defaultScrollSpeed }
            return min(3, max(0.4, UserDefaults.standard.double(forKey: scrollSpeedKey)))
        }
        set {
            let clamped = min(3, max(0.4, newValue))
            UserDefaults.standard.set(clamped, forKey: scrollSpeedKey)
            PreferencesCloudSync.shared.push(key: scrollSpeedKey, value: clamped)
        }
    }

    public static var metronomeBPM: Int {
        get {
            guard UserDefaults.standard.object(forKey: metronomeBPMKey) != nil else { return defaultMetronomeBPM }
            return min(240, max(40, UserDefaults.standard.integer(forKey: metronomeBPMKey)))
        }
        set {
            let clamped = min(240, max(40, newValue))
            UserDefaults.standard.set(clamped, forKey: metronomeBPMKey)
            PreferencesCloudSync.shared.push(key: metronomeBPMKey, value: clamped)
        }
    }

    /// Keys mirrored to iCloud KVS when the entitlement is enabled.
    public static let cloudSyncedKeys: [String] = [
        hideTablatureKey,
        hideChordsKey,
        hideChordDiagramsKey,
        metronomeBeatsKey,
        instrumentKey,
        fontSizeKey,
        columnCountKey,
        scrollModeKey,
        scrollSpeedKey,
        metronomeBPMKey,
        simplifyChordsKey,
    ]

    /// Pulls prefs from iCloud KVS (no-op without the ubiquity entitlement) and
    /// starts observing further remote changes.
    public static func startCloudSync() {
        PreferencesCloudSync.shared.start()
    }
}

/// Mirrors `GlobalReaderSettings` through `NSUbiquitousKeyValueStore`.
/// Without the iCloud KVS entitlement the store stays local-only.
public final class PreferencesCloudSync: @unchecked Sendable {
    public static let shared = PreferencesCloudSync()

    private let lock = NSLock()
    private var started = false
    private var applyingRemote = false

    private init() {}

    public func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !started else { return }
        started = true
        pullFromCloudLocked()
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            self?.pullFromCloud()
        }
        // Push current local values so a freshly entitled device seeds the cloud.
        pushAllToCloudLocked()
    }

    public func pullFromCloud() {
        lock.lock()
        defer { lock.unlock() }
        pullFromCloudLocked()
    }

    public func pushAllToCloud() {
        lock.lock()
        defer { lock.unlock() }
        pushAllToCloudLocked()
    }

    public func push(key: String, value: Any?) {
        lock.lock()
        defer { lock.unlock() }
        guard !applyingRemote else { return }
        let store = NSUbiquitousKeyValueStore.default
        if let value {
            store.set(value, forKey: key)
        } else {
            store.removeObject(forKey: key)
        }
        store.synchronize()
    }

    private func pullFromCloudLocked() {
        let store = NSUbiquitousKeyValueStore.default
        store.synchronize()
        applyingRemote = true
        defer { applyingRemote = false }

        let defaults = UserDefaults.standard
        for key in GlobalReaderSettings.cloudSyncedKeys {
            guard let value = store.object(forKey: key) else { continue }
            defaults.set(value, forKey: key)
        }
        NotificationCenter.default.post(name: .globalReaderSettingsDidChangeFromCloud, object: nil)
    }

    private func pushAllToCloudLocked() {
        guard !applyingRemote else { return }
        let defaults = UserDefaults.standard
        let store = NSUbiquitousKeyValueStore.default
        for key in GlobalReaderSettings.cloudSyncedKeys {
            if let value = defaults.object(forKey: key) {
                store.set(value, forKey: key)
            }
        }
        store.synchronize()
    }
}

public extension Notification.Name {
    static let globalReaderSettingsDidChangeFromCloud = Notification.Name(
        "globalReaderSettingsDidChangeFromCloud"
    )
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
