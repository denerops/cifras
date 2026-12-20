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

    func testArtistNumericIDAndExploreURL() {
        let html = #"<a href="/explorar/musicas/?artist=1417&amp;transcription=11">Letras</a>"#
        XCTAssertEqual(CifraClubParser.artistNumericID(in: html), 1417)
        XCTAssertNil(CifraClubParser.artistNumericID(in: "<html>sem link</html>"))
        XCTAssertEqual(
            CifraClubParser.artistExploreURL(artistID: 1417, page: 2).absoluteString,
            "https://www.cifraclub.com.br/explorar/musicas/?artist=1417&page=2"
        )
        XCTAssertEqual(
            CifraClubParser.artistExploreURL(artistID: 1417, page: 0).absoluteString,
            "https://www.cifraclub.com.br/explorar/musicas/?artist=1417&page=1"
        )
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

    func testParseArtistFeaturedSongsFromFixture() throws {
        let html = try loadFixture("oasis-artist")
        let base = URL(string: "https://www.cifraclub.com.br/oasis/")!
        let featured = CifraClubParser().parseArtistFeaturedSongs(
            html: html,
            artistSlug: "oasis",
            baseURL: base
        )

        XCTAssertEqual(featured.count, 15)
        XCTAssertEqual(featured[0].title, "Wonderwall")
        XCTAssertEqual(
            featured[0].sourceURL.absoluteString,
            "https://www.cifraclub.com.br/oasis/wonderwall/"
        )
        XCTAssertEqual(featured[0].hitsWeek, 282496)
        XCTAssertTrue(featured.contains(where: { $0.title == "Champagne Supernova" }))
    }

    func testReplaceCatalogStoresFeaturedRank() throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("artist-featured-\(UUID().uuidString).sqlite")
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

        let entries = [
            ArtistCatalogEntry(
                title: "Wonderwall",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!,
                sortIndex: 0,
                featuredRank: 0,
                hitsWeek: 282496
            ),
            ArtistCatalogEntry(
                title: "Live Forever",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/live-forever/")!,
                sortIndex: 1,
                featuredRank: 6,
                hitsWeek: 1096
            ),
            ArtistCatalogEntry(
                title: "Acquiesce",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/acquiesce/")!,
                sortIndex: 2
            ),
        ]
        try store.replaceCatalog(artistID: artist.id, slug: "oasis", entries: entries)

        let list = try store.songList(forArtistID: artist.id)
        XCTAssertEqual(list.count, 3)
        XCTAssertEqual(list[0].featuredRank, 0)
        XCTAssertEqual(list[0].hitsWeek, 282496)
        XCTAssertEqual(list[1].featuredRank, 6)
        XCTAssertNil(list[2].featuredRank)

        let featured = list.filter { $0.featuredRank != nil }
            .sorted { ($0.featuredRank ?? 0) < ($1.featuredRank ?? 0) }
        XCTAssertEqual(featured.map(\.title), ["Wonderwall", "Live Forever"])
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

    func testCifraVersionKindIgnoresSongSlug() {
        let cases: [(String, CifraVersionKind)] = [
            ("https://www.cifraclub.com.br/oasis/wonderwall/", .cifra),
            ("https://www.cifraclub.com.br/caetano-veloso/debaixo-dos-caracois-dos-seus-cabelos/", .cifra),
            ("https://www.cifraclub.com.br/legiao-urbana/plantas-embaixo-do-aquario/", .cifra),
            ("https://www.cifraclub.com.br/oasis/wonderwall/simplificada.html", .simplified),
            ("https://www.cifraclub.com.br/oasis/wonderwall/tabs-baixo/", .bass),
            ("https://www.cifraclub.com.br/oasis/wonderwall/baixo/", .bass),
            ("https://www.cifraclub.com.br/oasis/wonderwall/tabs-bateria/", .drums),
            ("https://www.cifraclub.com.br/oasis/wonderwall/guitarpro/", .other),
        ]
        for (raw, expected) in cases {
            let url = URL(string: raw)!
            XCTAssertEqual(CifraVersionKind(sourceURL: url), expected, raw)
        }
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
