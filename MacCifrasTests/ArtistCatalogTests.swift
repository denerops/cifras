import XCTest
@testable import MacCifrasCore

final class ArtistCatalogTests: XCTestCase {
    func testArtistSlugFromSongURL() {
        let url = URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!
        XCTAssertEqual(CifraClubParser.artistSlug(from: url), "oasis")
        XCTAssertEqual(
            CifraClubParser.artistSongsListURL(slug: "oasis").absoluteString,
            "https://www.cifraclub.com.br/oasis/musicas.html"
        )
    }

    func testArtistSlugFromMusicasListURL() {
        let url = URL(string: "https://www.cifraclub.com.br/oasis/musicas.html")!
        XCTAssertEqual(CifraClubParser.artistSlug(from: url), "oasis")
    }

    func testParseArtistSongListFromFixture() throws {
        let html = try loadFixture("oasis-musicas")
        let base = URL(string: "https://www.cifraclub.com.br/oasis/musicas.html")!
        let entries = CifraClubParser().parseArtistSongList(
            html: html,
            artistSlug: "oasis",
            baseURL: base
        )

        XCTAssertGreaterThanOrEqual(entries.count, 3)
        XCTAssertEqual(entries[0].title, "Wonderwall")
        XCTAssertEqual(
            entries[0].sourceURL.absoluteString,
            "https://www.cifraclub.com.br/oasis/wonderwall/"
        )
        XCTAssertTrue(entries.contains(where: { $0.title == "Don't Look Back In Anger" }))
        XCTAssertTrue(entries.contains(where: { $0.title == "Champagne Supernova" }))
        XCTAssertFalse(entries.contains(where: { $0.sourceURL.absoluteString.contains("musicas") }))
    }

    func testReplaceCatalogAndSongListMerge() throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("artist-catalog-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let store = try SongStore(databaseURL: dbURL)
        let song = SongDocument(
            id: "1",
            title: "Wonderwall",
            artist: "Oasis",
            key: "Em",
            capo: 2,
            tuning: "E A D G B E",
            sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!,
            tokens: [],
            chords: []
        )
        _ = try store.upsert(song: song)

        let artist = try XCTUnwrap(store.artist(named: "Oasis"))
        XCTAssertEqual(artist.slug, "oasis")
        XCTAssertTrue(store.needsCatalogSync(artistID: artist.id))

        let entries = [
            ArtistCatalogEntry(
                title: "Wonderwall",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!,
                sortIndex: 0
            ),
            ArtistCatalogEntry(
                title: "Live Forever",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/live-forever/")!,
                sortIndex: 1
            ),
        ]
        try store.replaceCatalog(artistID: artist.id, slug: "oasis", entries: entries)
        XCTAssertFalse(store.needsCatalogSync(artistID: artist.id))

        let list = try store.songList(forArtistID: artist.id)
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list[0].title, "Wonderwall")
        XCTAssertTrue(list[0].isDownloaded)
        XCTAssertNotNil(list[0].storedSongID)
        XCTAssertEqual(list[1].title, "Live Forever")
        XCTAssertFalse(list[1].isDownloaded)
        XCTAssertNil(list[1].storedSongID)

        let refreshed = try XCTUnwrap(store.artist(named: "Oasis"))
        XCTAssertEqual(refreshed.catalogCount, 2)
        XCTAssertEqual(refreshed.songCount, 1)
        XCTAssertEqual(refreshed.listCount, 2)

        let catalogHit = try store.search("live")
        XCTAssertTrue(catalogHit.songs.contains(where: { $0.title == "Live Forever" && !$0.isDownloaded }))

        let downloadedHit = try store.search("wond")
        XCTAssertEqual(downloadedHit.songs.filter { $0.title == "Wonderwall" }.count, 1)
        XCTAssertTrue(downloadedHit.songs.contains(where: { $0.title == "Wonderwall" && $0.isDownloaded }))
    }

    func testBackgroundUpsertDoesNotAppearInRecents() throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("artist-bulk-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let store = try SongStore(databaseURL: dbURL)
        let opened = SongDocument(
            id: "1",
            title: "Wonderwall",
            artist: "Oasis",
            key: "Em",
            capo: 2,
            tuning: "E A D G B E",
            sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!,
            tokens: [],
            chords: []
        )
        let background = SongDocument(
            id: "2",
            title: "Live Forever",
            artist: "Oasis",
            key: "G",
            capo: 0,
            tuning: "E A D G B E",
            sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/live-forever/")!,
            tokens: [],
            chords: []
        )

        _ = try store.upsert(song: opened, touchAccess: true)
        _ = try store.upsert(song: background, touchAccess: false)

        let recent = try store.recentSongs()
        XCTAssertEqual(recent.map(\.title), ["Wonderwall"])
    }

    private func loadFixture(_ name: String) throws -> String {
        #if SWIFT_PACKAGE
        let url = Bundle.module.url(forResource: name, withExtension: "html", subdirectory: nil)
            ?? Bundle.module.url(forResource: name, withExtension: "html", subdirectory: "Fixtures")
        if let url {
            return try String(contentsOf: url, encoding: .utf8)
        }
        #endif

        let bundle = Bundle(for: ArtistCatalogTests.self)
        if let url = bundle.url(forResource: name, withExtension: "html")
            ?? bundle.url(forResource: name, withExtension: "html", subdirectory: "Fixtures")
        {
            return try String(contentsOf: url, encoding: .utf8)
        }

        let path = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/\(name).html")
        return try String(contentsOf: path, encoding: .utf8)
    }
}
