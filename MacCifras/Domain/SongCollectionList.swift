import Foundation

public enum SongCollectionKind: Hashable, Sendable {
    case recents
    case favorites

    public var title: String {
        switch self {
        case .recents: "Recentes"
        case .favorites: "Favoritos"
        }
    }
}

public enum SongListFilter: Hashable, Sendable {
    /// Newest first, in the order the store already returned.
    case recent
    case initial(String)
}

public struct SongListSection: Identifiable, Equatable, Sendable {
    public let title: String
    public let songs: [StoredSongSummary]

    public var id: String { title }

    public init(title: String, songs: [StoredSongSummary]) {
        self.title = title
        self.songs = songs
    }
}

public enum SongCollectionList {
    public static func countText(for count: Int) -> String {
        switch count {
        case 0: "Nenhuma música"
        case 1: "1 música"
        default: "\(count) músicas"
        }
    }

    public static func initials(in songs: [StoredSongSummary]) -> [String] {
        var letters = Set<Character>()
        for song in songs {
            if let letter = SearchText.initialLetter(for: song.title) {
                letters.insert(letter)
            }
        }
        return letters.sorted().map(String.init)
    }

    /// Accent-insensitive match on the title or the artist. An empty query returns `songs`.
    public static func matching(_ songs: [StoredSongSummary], query: String) -> [StoredSongSummary] {
        let folded = SearchText.fold(query)
        guard !folded.isEmpty else { return songs }
        return songs.filter {
            SearchText.fold($0.title).contains(folded) || SearchText.fold($0.artistName).contains(folded)
        }
    }

    /// `.recent` keeps the incoming order. A letter keeps only those titles and sorts them.
    public static func apply(_ filter: SongListFilter, to songs: [StoredSongSummary]) -> [StoredSongSummary] {
        switch filter {
        case .recent:
            return songs
        case .initial(let letter):
            return songs
                .filter { SearchText.initialLetter(for: $0.title).map(String.init) == letter }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
    }

    /// Groups by when the song was last opened. Input order is kept inside each group,
    /// so a newest-first list stays newest-first. Empty groups are omitted.
    public static func recentSections(
        _ songs: [StoredSongSummary],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [SongListSection] {
        let startOfToday = calendar.startOfDay(for: now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday
        var today: [StoredSongSummary] = []
        var week: [StoredSongSummary] = []
        var earlier: [StoredSongSummary] = []
        for song in songs {
            if song.accessedAt >= startOfToday {
                today.append(song)
            } else if song.accessedAt >= startOfWeek {
                week.append(song)
            } else {
                earlier.append(song)
            }
        }
        return [
            SongListSection(title: "Hoje", songs: today),
            SongListSection(title: "Esta semana", songs: week),
            SongListSection(title: "Antes", songs: earlier),
        ].filter { !$0.songs.isEmpty }
    }
}
