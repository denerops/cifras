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

    func testRenameReorderFavoriteAndNote() throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("playlists-extra-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let store = try SongStore(databaseURL: dbURL)
        func addSong(id: String, title: String) throws -> StoredSongSummary {
            try store.upsert(song: SongDocument(
                id: id, title: title, artist: "Oasis", key: "Em", capo: 0, tuning: "",
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/\(id)/")!,
                tokens: [], chords: []
            ))
        }
        let first = try addSong(id: "1", title: "One")
        let second = try addSong(id: "2", title: "Two")

        let playlist = try store.createPlaylist(name: "Show")
        try store.addSongToPlaylist(playlistID: playlist.id, songID: first.id)
        try store.addSongToPlaylist(playlistID: playlist.id, songID: second.id)
        try store.reorderPlaylistSongs(playlistID: playlist.id, songIDs: [second.id, first.id])
        XCTAssertEqual(try store.songsInPlaylist(playlistID: playlist.id).map(\.title), ["Two", "One"])

        try store.renamePlaylist(id: playlist.id, name: "Show 2")
        XCTAssertEqual(try store.playlists().first?.name, "Show 2")

        try store.setFavorite(songID: first.id, isFavorite: true)
        XCTAssertEqual(try store.favoriteSongIDs(), [first.id])
        XCTAssertEqual(try store.favoriteSongs().map(\.title), ["One"])
        try store.setFavorite(songID: first.id, isFavorite: false)
        XCTAssertTrue(try store.favoriteSongs().isEmpty)

        try store.setSongNote(songID: first.id, text: "Entrar no refrão baixo")
        XCTAssertEqual(try store.songNote(songID: first.id), "Entrar no refrão baixo")
        try store.setSongNote(songID: first.id, text: " ")
        XCTAssertEqual(try store.songNote(songID: first.id), "")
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
