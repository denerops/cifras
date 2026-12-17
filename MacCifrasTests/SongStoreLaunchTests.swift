import XCTest
@testable import MacCifrasCore

final class SongStoreLaunchTests: XCTestCase {
    func testReopenSkipsLegacyTextRepairAndKeepsSongs() throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("launch-\(UUID().uuidString).sqlite")
        defer { removeSQLiteFiles(at: dbURL) }

        var store: SongStore? = try SongStore(databaseURL: dbURL)
        XCTAssertTrue(try XCTUnwrap(store).didRunLegacyTextRepair)
        XCTAssertEqual(try XCTUnwrap(store).schemaUserVersion(), 1)

        _ = try XCTUnwrap(store).upsert(song: sampleSong(title: "Wonderwall", slug: "wonderwall"))
        store = nil

        let reopened = try SongStore(databaseURL: dbURL)
        XCTAssertFalse(reopened.didRunLegacyTextRepair)
        XCTAssertEqual(reopened.schemaUserVersion(), 1)
        XCTAssertEqual(try reopened.recentSongs(limit: 5).map(\.title), ["Wonderwall"])
    }

    func testLibrarySnapshotMatchesIndividualQueries() throws {
        let store = try SongStore(inMemory: true)
        _ = try store.upsert(song: sampleSong(title: "Wonderwall", slug: "wonderwall"))
        _ = try store.upsert(song: sampleSong(title: "Live Forever", slug: "live-forever"))
        let songID = try XCTUnwrap(store.recentSongs(limit: 1).first).id
        try store.setFavorite(songID: songID, isFavorite: true)

        let snapshot = try store.librarySnapshot()
        XCTAssertEqual(snapshot.recentSongs.map(\.title), try store.recentSongs(limit: nil).map(\.title))
        XCTAssertEqual(snapshot.artists.map(\.id), try store.artists().map(\.id))
        XCTAssertEqual(snapshot.recentArtists.map(\.id), try store.recentArtists(limit: 10).map(\.id))
        XCTAssertEqual(snapshot.favoriteSongIDs, Set(try store.favoriteSongs().map(\.id)))
        XCTAssertEqual(snapshot.bookmarkedSongIDs, try store.songIDsInAnyPlaylist())
        XCTAssertEqual(snapshot.playlists.map(\.id), try store.playlists().map(\.id))
    }

    func testInMemoryStoreRoundTrip() throws {
        let store = try SongStore(inMemory: true)
        _ = try store.upsert(song: sampleSong(title: "Live Forever", slug: "live-forever"))
        XCTAssertEqual(try store.recentSongs(limit: 5).map(\.title), ["Live Forever"])
        XCTAssertEqual(try store.artists().map(\.name), ["Oasis"])
    }

    func testReplaceCatalogWritesManyEntriesInOnePass() throws {
        let store = try SongStore(inMemory: true)
        _ = try store.upsert(song: sampleSong(title: "Wonderwall", slug: "wonderwall"))
        let artist = try XCTUnwrap(store.artist(named: "Oasis"))

        let entries = (0..<120).map { index in
            ArtistCatalogEntry(
                title: "Song \(index)",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/song-\(index)/")!,
                sortIndex: index,
                featuredRank: index < 3 ? index : nil,
                hitsWeek: index < 3 ? 1000 - index : nil
            )
        }
        try store.replaceCatalog(artistID: artist.id, slug: "oasis", entries: entries)

        let list = try store.songList(forArtistID: artist.id)
        XCTAssertGreaterThanOrEqual(list.count, 120)
        XCTAssertEqual(list.first?.title, "Song 0")
    }

    private func sampleSong(title: String, slug: String) -> SongDocument {
        SongDocument(
            id: slug,
            title: title,
            artist: "Oasis",
            key: "Em",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/\(slug)/")!,
            tokens: [],
            chords: []
        )
    }

    private func removeSQLiteFiles(at url: URL) {
        let fm = FileManager.default
        try? fm.removeItem(at: url)
        try? fm.removeItem(at: URL(fileURLWithPath: url.path + "-wal"))
        try? fm.removeItem(at: URL(fileURLWithPath: url.path + "-shm"))
    }
}
