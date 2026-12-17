import XCTest
@testable import MacCifrasCore

final class SongCollectionListTests: XCTestCase {
    private var calendar: Calendar!

    override func setUp() {
        super.setUp()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        self.calendar = calendar
    }

    func testRecentSectionsSplitTodayWeekAndEarlier() {
        // Thursday 17 Dec 2026. Week starts Monday 14.
        let now = date(2026, 12, 17, hour: 15)
        let songs = [
            song(id: 1, title: "Hoje cedo", accessedAt: date(2026, 12, 17, hour: 9)),
            song(id: 2, title: "Hoje tarde", accessedAt: date(2026, 12, 17, hour: 14)),
            song(id: 3, title: "Ontem", accessedAt: date(2026, 12, 16, hour: 20)),
            song(id: 4, title: "Segunda", accessedAt: date(2026, 12, 14, hour: 8)),
            song(id: 5, title: "Domingo", accessedAt: date(2026, 12, 13, hour: 22)),
        ]

        let sections = SongCollectionList.recentSections(songs, now: now, calendar: calendar)
        XCTAssertEqual(sections.map(\.title), ["Hoje", "Esta semana", "Antes"])
        XCTAssertEqual(sections[0].songs.map(\.id), [1, 2])
        XCTAssertEqual(sections[1].songs.map(\.id), [3, 4])
        XCTAssertEqual(sections[2].songs.map(\.id), [5])
    }

    func testRecentSectionsOmitEmptyGroups() {
        let now = date(2026, 12, 17, hour: 15)
        let songs = [song(id: 1, title: "Só hoje", accessedAt: date(2026, 12, 17, hour: 10))]
        let sections = SongCollectionList.recentSections(songs, now: now, calendar: calendar)
        XCTAssertEqual(sections.map(\.title), ["Hoje"])
    }

    func testSearchMatchesTitleOrArtistWithoutAccents() {
        let songs = [
            song(id: 1, title: "Tempo Perdido", artist: "Legião Urbana", accessedAt: date(2026, 12, 17)),
            song(id: 2, title: "Ana", artist: "Outro", accessedAt: date(2026, 12, 17)),
        ]
        XCTAssertEqual(SongCollectionList.matching(songs, query: "legiao").map(\.id), [1])
        XCTAssertEqual(SongCollectionList.matching(songs, query: "  ").map(\.id), [1, 2])
    }

    func testLetterFilterSortsTitlesAndRecentKeepsOrder() {
        let songs = [
            song(id: 1, title: "Zebra", accessedAt: date(2026, 12, 17)),
            song(id: 2, title: "Água", accessedAt: date(2026, 12, 16)),
            song(id: 3, title: "Amor", accessedAt: date(2026, 12, 15)),
        ]
        XCTAssertEqual(SongCollectionList.apply(.recent, to: songs).map(\.id), [1, 2, 3])
        XCTAssertEqual(SongCollectionList.apply(.initial("A"), to: songs).map(\.title), ["Água", "Amor"])
        XCTAssertEqual(SongCollectionList.initials(in: songs), ["A", "Z"])
    }

    func testCountText() {
        XCTAssertEqual(SongCollectionList.countText(for: 0), "Nenhuma música")
        XCTAssertEqual(SongCollectionList.countText(for: 1), "1 música")
        XCTAssertEqual(SongCollectionList.countText(for: 12), "12 músicas")
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func song(
        id: Int64,
        title: String,
        artist: String = "Artista",
        accessedAt: Date
    ) -> StoredSongSummary {
        StoredSongSummary(
            id: id,
            externalID: "\(id)",
            title: title,
            artistID: 1,
            artistName: artist,
            sourceURL: URL(string: "https://example.com/\(id)")!,
            key: "G",
            capo: 0,
            accessedAt: accessedAt
        )
    }
}
