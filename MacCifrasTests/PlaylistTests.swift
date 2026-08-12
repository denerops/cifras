import XCTest
@testable import MacCifrasCore

final class PlaylistTests: XCTestCase {
    func testCreatePlaylistAndAddSong() throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("playlists-\(UUID().uuidString).sqlite")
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
        let summary = try store.upsert(song: song)

        let playlist = try store.createPlaylist(name: "Favoritas")
        XCTAssertEqual(playlist.name, "Favoritas")
        XCTAssertEqual(playlist.songCount, 0)

        try store.addSongToPlaylist(playlistID: playlist.id, songID: summary.id)

        let playlists = try store.playlists()
        XCTAssertEqual(playlists.count, 1)
        XCTAssertEqual(playlists[0].songCount, 1)

        let songs = try store.songsInPlaylist(playlistID: playlist.id)
        XCTAssertEqual(songs.map(\.title), ["Wonderwall"])

        let membership = try store.playlistIDsContaining(songID: summary.id)
        XCTAssertEqual(membership, [playlist.id])

        try store.addSongToPlaylist(playlistID: playlist.id, songID: summary.id)
        XCTAssertEqual(try store.songsInPlaylist(playlistID: playlist.id).count, 1)

        try store.removeSongFromPlaylist(playlistID: playlist.id, songID: summary.id)
        XCTAssertTrue(try store.songsInPlaylist(playlistID: playlist.id).isEmpty)
    }

    func testDeletePlaylistCascades() throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("playlists-cascade-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let store = try SongStore(databaseURL: dbURL)
        let summary = try store.upsert(
            song: SongDocument(
                id: "1",
                title: "Wonderwall",
                artist: "Oasis",
                key: "Em",
                capo: 0,
                tuning: "",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!,
                tokens: [],
                chords: []
            )
        )
        let playlist = try store.createPlaylist(name: "Test")
        try store.addSongToPlaylist(playlistID: playlist.id, songID: summary.id)
        try store.deletePlaylist(id: playlist.id)

        XCTAssertTrue(try store.playlists().isEmpty)
        XCTAssertEqual(try store.songs(forArtistID: try XCTUnwrap(store.artist(named: "Oasis")).id).count, 1)
    }
}
