import Foundation
import SQLite3

public enum SongStoreError: LocalizedError, Sendable {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
    case notFound
    case encodeFailed
    case decodeFailed

    public var errorDescription: String? {
        switch self {
        case .openFailed(let message): return "Não foi possível abrir o banco: \(message)"
        case .prepareFailed(let message): return "Erro SQL: \(message)"
        case .stepFailed(let message): return "Falha ao gravar/ler: \(message)"
        case .notFound: return "Cifra não encontrada no histórico."
        case .encodeFailed: return "Não foi possível serializar a cifra."
        case .decodeFailed: return "Não foi possível ler a cifra salva."
        }
    }
}

public final class SongStore: @unchecked Sendable {
    /// Bump when a new one-shot data repair must run on existing libraries.
    private static let schemaUserVersion: Int32 = 1

    private var db: OpaquePointer?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let queue = DispatchQueue(label: "br.com.maccifras.songstore")
    /// Matches SQLite's SQLITE_TRANSIENT destructor.
    private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    /// Set during `init` when escaped-text / search-index repair actually ran.
    private(set) var didRunLegacyTextRepair = false

    public init(databaseURL: URL? = nil, inMemory: Bool = false) throws {
        var handle: OpaquePointer?
        if inMemory {
            if sqlite3_open(":memory:", &handle) != SQLITE_OK {
                let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
                throw SongStoreError.openFailed(message)
            }
        } else {
            let url = try databaseURL ?? Self.defaultDatabaseURL()
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if sqlite3_open(url.path, &handle) != SQLITE_OK {
                let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
                throw SongStoreError.openFailed(message)
            }
        }
        db = handle
        try execute("PRAGMA foreign_keys = ON;")
        try execute("PRAGMA busy_timeout = 5000;")
        // WAL is a no-op for :memory: databases; ignore the result.
        _ = try? execute("PRAGMA journal_mode = WAL;")
        _ = try? execute("PRAGMA synchronous = NORMAL;")
        try migrate()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    public static func defaultDatabaseURL() throws -> URL {
        let root = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return root
            .appendingPathComponent("MacCifras", isDirectory: true)
            .appendingPathComponent("library.sqlite", isDirectory: false)
    }

    // MARK: - Public API

    /// - Parameter touchAccess: When `true` (default), marks the song as recently opened.
    ///   Background catalog downloads pass `false` so they don't flood Recentes.
    public func upsert(
        song: SongDocument,
        artistImageURL: URL? = nil,
        touchAccess: Bool = true
    ) throws -> StoredSongSummary {
        try queue.sync {
            guard let payload = try? encoder.encode(song),
                  let payloadJSON = String(data: payload, encoding: .utf8)
            else {
                throw SongStoreError.encodeFailed
            }

            let now = Date().timeIntervalSince1970
            // 0 = never opened by the user (excluded from Recentes).
            let accessedAt = touchAccess ? now : 0
            let slug = CifraClubParser.artistSlug(from: song.sourceURL)
            let artistID = try upsertArtist(named: song.artist, imageURL: artistImageURL, slug: slug)
            let sourceURL = song.sourceURL.absoluteString
            let titleNormalized = SearchText.fold(song.title)

            let accessUpdate = touchAccess
                ? "accessed_at = excluded.accessed_at"
                : "accessed_at = songs.accessed_at"

            let sql = """
            INSERT INTO songs (
              external_id, artist_id, title, title_normalized, source_url, key_name, capo, tuning, payload_json, accessed_at, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(source_url) DO UPDATE SET
              external_id = excluded.external_id,
              artist_id = excluded.artist_id,
              title = excluded.title,
              title_normalized = excluded.title_normalized,
              key_name = excluded.key_name,
              capo = excluded.capo,
              tuning = excluded.tuning,
              payload_json = excluded.payload_json,
              \(accessUpdate)
            RETURNING id, external_id, title, artist_id, source_url, key_name, capo, accessed_at;
            """

            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }

            bind(statement, 1, song.id)
            bind(statement, 2, artistID)
            bind(statement, 3, song.title)
            bind(statement, 4, titleNormalized)
            bind(statement, 5, sourceURL)
            bind(statement, 6, SongKey.normalized(song.key))
            bind(statement, 7, Int64(song.capo))
            bind(statement, 8, song.tuning)
            bind(statement, 9, payloadJSON)
            bind(statement, 10, accessedAt)
            bind(statement, 11, now)

            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw SongStoreError.stepFailed(errmsg())
            }

            return StoredSongSummary(
                id: sqlite3_column_int64(statement, 0),
                externalID: columnText(statement, 1),
                title: columnText(statement, 2),
                artistID: sqlite3_column_int64(statement, 3),
                artistName: song.artist,
                sourceURL: URL(string: columnText(statement, 4)) ?? song.sourceURL,
                key: SongKey.normalized(columnText(statement, 5)),
                capo: Int(sqlite3_column_int(statement, 6)),
                accessedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 7))
            )
        }
    }

    public func touch(songID: Int64) throws {
        try queue.sync {
            let sql = "UPDATE songs SET accessed_at = ? WHERE id = ?;"
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, Date().timeIntervalSince1970)
            bind(statement, 2, songID)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    public func loadSong(id: Int64) throws -> SongDocument {
        try queue.sync {
            let sql = "SELECT payload_json FROM songs WHERE id = ? LIMIT 1;"
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, id)
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw SongStoreError.notFound
            }
            let json = columnText(statement, 0)
            guard let data = json.data(using: .utf8),
                  let song = try? decoder.decode(SongDocument.self, from: data)
            else {
                throw SongStoreError.decodeFailed
            }
            return normalized(song)
        }
    }

    public func songID(forSourceURL url: URL) throws -> Int64? {
        try queue.sync {
            let sql = "SELECT id FROM songs WHERE source_url = ? LIMIT 1;"
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, url.absoluteString)
            guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
            return sqlite3_column_int64(statement, 0)
        }
    }

    public func loadPrefs(songID: Int64) throws -> ReaderSongPrefs? {
        try queue.sync {
            let sql = """
            SELECT song_id, transpose, column_count, font_size, instrument, hide_tablature,
                   content_mode, scroll_mode, scroll_speed, metronome_bpm
            FROM song_prefs
            WHERE song_id = ?
            LIMIT 1;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, songID)
            guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
            let contentMode = ReaderContentMode(rawValue: columnText(statement, 6)) ?? .full
            let scrollMode = ReaderScrollMode(rawValue: columnText(statement, 7)) ?? .pages
            let instrumentRaw = Int(sqlite3_column_int(statement, 4))
            return ReaderSongPrefs(
                songID: sqlite3_column_int64(statement, 0),
                transpose: Int(sqlite3_column_int(statement, 1)),
                columnCount: Int(sqlite3_column_int(statement, 2)),
                fontSize: sqlite3_column_double(statement, 3),
                instrument: InstrumentKind(rawValue: instrumentRaw) ?? .guitar,
                hideTablature: sqlite3_column_int(statement, 5) != 0,
                contentMode: contentMode,
                scrollMode: scrollMode,
                scrollSpeed: sqlite3_column_double(statement, 8),
                metronomeBPM: Int(sqlite3_column_int(statement, 9))
            )
        }
    }

    public func upsertPrefs(_ prefs: ReaderSongPrefs) throws {
        try queue.sync {
            let sql = """
            INSERT INTO song_prefs (
              song_id, transpose, column_count, font_size, instrument, hide_tablature,
              content_mode, scroll_mode, scroll_speed, metronome_bpm
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(song_id) DO UPDATE SET
              transpose = excluded.transpose,
              column_count = excluded.column_count,
              font_size = excluded.font_size,
              instrument = excluded.instrument,
              hide_tablature = excluded.hide_tablature,
              content_mode = excluded.content_mode,
              scroll_mode = excluded.scroll_mode,
              scroll_speed = excluded.scroll_speed,
              metronome_bpm = excluded.metronome_bpm;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, prefs.songID)
            bind(statement, 2, Int64(prefs.transpose))
            bind(statement, 3, Int64(prefs.columnCount))
            bind(statement, 4, prefs.fontSize)
            bind(statement, 5, Int64(prefs.instrument.rawValue))
            bind(statement, 6, Int64(prefs.hideTablature ? 1 : 0))
            bind(statement, 7, prefs.contentMode.rawValue)
            bind(statement, 8, prefs.scrollMode.rawValue)
            bind(statement, 9, prefs.scrollSpeed)
            bind(statement, 10, Int64(prefs.metronomeBPM))
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    /// Pass `nil` to return every song that has been opened.
    public func recentSongs(limit: Int? = 10) throws -> [StoredSongSummary] {
        try queue.sync { try recentSongsUnlocked(limit: limit) }
    }

    /// Recents, artists, playlists, favorites and bookmarks in one queue hop.
    public func librarySnapshot() throws -> LibrarySnapshot {
        try queue.sync {
            let favorites = try favoriteSongsUnlocked()
            return LibrarySnapshot(
                recentSongs: try recentSongsUnlocked(limit: nil),
                artists: try artistsUnlocked(limit: 200),
                recentArtists: try recentArtistsUnlocked(limit: 10),
                playlists: try playlistsUnlocked(),
                favoriteSongs: favorites,
                favoriteSongIDs: Set(favorites.map(\.id)),
                bookmarkedSongIDs: try playlistSongIDsUnlocked()
            )
        }
    }

    private func recentSongsUnlocked(limit: Int?) throws -> [StoredSongSummary] {
        var sql = """
        SELECT s.id, s.external_id, s.title, s.artist_id, a.name, s.source_url, s.key_name, s.capo, s.accessed_at
        FROM songs s
        JOIN artists a ON a.id = s.artist_id
        WHERE s.accessed_at > 0
        ORDER BY s.accessed_at DESC
        """
        if limit != nil {
            sql += "\nLIMIT ?;"
        } else {
            sql += ";"
        }
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        if let limit {
            bind(statement, 1, Int64(max(limit, 0)))
        }
        return mapSongSummaries(statement)
    }

    // MARK: - Playlists

    public func playlists() throws -> [StoredPlaylist] {
        try queue.sync { try playlistsUnlocked() }
    }

    private func playlistsUnlocked() throws -> [StoredPlaylist] {
        let sql = """
        SELECT p.id, p.name, p.created_at, p.updated_at,
               COUNT(ps.song_id) AS song_count
        FROM playlists p
        LEFT JOIN playlist_songs ps ON ps.playlist_id = p.id
        GROUP BY p.id
        ORDER BY p.updated_at DESC, p.name COLLATE NOCASE ASC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        return mapPlaylists(statement)
    }

    public func createPlaylist(name: String) throws -> StoredPlaylist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SongStoreError.prepareFailed("Nome da playlist vazio.") }

        return try queue.sync {
            let now = Date().timeIntervalSince1970
            let sql = """
            INSERT INTO playlists (name, created_at, updated_at)
            VALUES (?, ?, ?)
            RETURNING id, name, created_at, updated_at;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, trimmed)
            bind(statement, 2, now)
            bind(statement, 3, now)
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw SongStoreError.stepFailed(errmsg())
            }
            return StoredPlaylist(
                id: sqlite3_column_int64(statement, 0),
                name: columnText(statement, 1),
                songCount: 0,
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 2)),
                updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 3))
            )
        }
    }

    public func deletePlaylist(id: Int64) throws {
        try queue.sync {
            let statement = try prepare("DELETE FROM playlists WHERE id = ?;")
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, id)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    public func songsInPlaylist(playlistID: Int64) throws -> [StoredSongSummary] {
        try queue.sync {
            let sql = """
            SELECT s.id, s.external_id, s.title, s.artist_id, a.name, s.source_url, s.key_name, s.capo, s.accessed_at
            FROM playlist_songs ps
            JOIN songs s ON s.id = ps.song_id
            JOIN artists a ON a.id = s.artist_id
            WHERE ps.playlist_id = ?
            ORDER BY ps.sort_index ASC, ps.added_at ASC;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, playlistID)
            return mapSongSummaries(statement)
        }
    }

    public func addSongToPlaylist(playlistID: Int64, songID: Int64) throws {
        try queue.sync {
            let countSQL = """
            SELECT COALESCE(MAX(sort_index), -1) FROM playlist_songs WHERE playlist_id = ?;
            """
            let countStatement = try prepare(countSQL)
            defer { sqlite3_finalize(countStatement) }
            bind(countStatement, 1, playlistID)
            var nextIndex: Int64 = 0
            if sqlite3_step(countStatement) == SQLITE_ROW {
                nextIndex = sqlite3_column_int64(countStatement, 0) + 1
            }

            let now = Date().timeIntervalSince1970
            let insert = try prepare("""
            INSERT INTO playlist_songs (playlist_id, song_id, sort_index, added_at)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(playlist_id, song_id) DO NOTHING;
            """)
            defer { sqlite3_finalize(insert) }
            bind(insert, 1, playlistID)
            bind(insert, 2, songID)
            bind(insert, 3, nextIndex)
            bind(insert, 4, now)
            guard sqlite3_step(insert) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }

            let touch = try prepare("UPDATE playlists SET updated_at = ? WHERE id = ?;")
            defer { sqlite3_finalize(touch) }
            bind(touch, 1, now)
            bind(touch, 2, playlistID)
            guard sqlite3_step(touch) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    public func removeSongFromPlaylist(playlistID: Int64, songID: Int64) throws {
        try queue.sync {
            let delete = try prepare("""
            DELETE FROM playlist_songs WHERE playlist_id = ? AND song_id = ?;
            """)
            defer { sqlite3_finalize(delete) }
            bind(delete, 1, playlistID)
            bind(delete, 2, songID)
            guard sqlite3_step(delete) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }

            let now = Date().timeIntervalSince1970
            let touch = try prepare("UPDATE playlists SET updated_at = ? WHERE id = ?;")
            defer { sqlite3_finalize(touch) }
            bind(touch, 1, now)
            bind(touch, 2, playlistID)
            guard sqlite3_step(touch) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    public func renamePlaylist(id: Int64, name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SongStoreError.prepareFailed("Nome da playlist vazio.") }
        try queue.sync {
            let statement = try prepare("UPDATE playlists SET name = ?, updated_at = ? WHERE id = ?;")
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, trimmed)
            bind(statement, 2, Date().timeIntervalSince1970)
            bind(statement, 3, id)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    /// Persists a new order for the songs of a playlist (setlist order).
    public func reorderPlaylistSongs(playlistID: Int64, songIDs: [Int64]) throws {
        try queue.sync {
            for (index, songID) in songIDs.enumerated() {
                let statement = try prepare(
                    "UPDATE playlist_songs SET sort_index = ? WHERE playlist_id = ? AND song_id = ?;"
                )
                defer { sqlite3_finalize(statement) }
                bind(statement, 1, Int64(index))
                bind(statement, 2, playlistID)
                bind(statement, 3, songID)
                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw SongStoreError.stepFailed(errmsg())
                }
            }
        }
    }

    public func setFavorite(songID: Int64, isFavorite: Bool) throws {
        try queue.sync {
            if isFavorite {
                let statement = try prepare(
                    "INSERT INTO song_favorites (song_id, added_at) VALUES (?, ?) ON CONFLICT(song_id) DO NOTHING;"
                )
                defer { sqlite3_finalize(statement) }
                bind(statement, 1, songID)
                bind(statement, 2, Date().timeIntervalSince1970)
                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw SongStoreError.stepFailed(errmsg())
                }
            } else {
                let statement = try prepare("DELETE FROM song_favorites WHERE song_id = ?;")
                defer { sqlite3_finalize(statement) }
                bind(statement, 1, songID)
                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw SongStoreError.stepFailed(errmsg())
                }
            }
        }
    }

    public func favoriteSongIDs() throws -> Set<Int64> {
        try queue.sync {
            let statement = try prepare("SELECT song_id FROM song_favorites;")
            defer { sqlite3_finalize(statement) }
            var ids = Set<Int64>()
            while sqlite3_step(statement) == SQLITE_ROW {
                ids.insert(sqlite3_column_int64(statement, 0))
            }
            return ids
        }
    }

    public func favoriteSongs() throws -> [StoredSongSummary] {
        try queue.sync { try favoriteSongsUnlocked() }
    }

    private func favoriteSongsUnlocked() throws -> [StoredSongSummary] {
        let sql = """
        SELECT s.id, s.external_id, s.title, s.artist_id, a.name, s.source_url, s.key_name, s.capo, s.accessed_at
        FROM song_favorites f
        JOIN songs s ON s.id = f.song_id
        JOIN artists a ON a.id = s.artist_id
        ORDER BY f.added_at DESC;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        return mapSongSummaries(statement)
    }

    public func songNote(songID: Int64) throws -> String {
        try queue.sync {
            let statement = try prepare("SELECT text FROM song_notes WHERE song_id = ?;")
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, songID)
            guard sqlite3_step(statement) == SQLITE_ROW else { return "" }
            return columnText(statement, 0)
        }
    }

    public func setSongNote(songID: Int64, text: String) throws {
        try queue.sync {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                let statement = try prepare("DELETE FROM song_notes WHERE song_id = ?;")
                defer { sqlite3_finalize(statement) }
                bind(statement, 1, songID)
                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw SongStoreError.stepFailed(errmsg())
                }
            } else {
                let statement = try prepare("""
                INSERT INTO song_notes (song_id, text, updated_at) VALUES (?, ?, ?)
                ON CONFLICT(song_id) DO UPDATE SET text = excluded.text, updated_at = excluded.updated_at;
                """)
                defer { sqlite3_finalize(statement) }
                bind(statement, 1, songID)
                bind(statement, 2, trimmed)
                bind(statement, 3, Date().timeIntervalSince1970)
                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw SongStoreError.stepFailed(errmsg())
                }
            }
        }
    }

    public func songIDsInAnyPlaylist() throws -> Set<Int64> {
        try queue.sync { try playlistSongIDsUnlocked() }
    }

    private func playlistSongIDsUnlocked() throws -> Set<Int64> {
        let statement = try prepare("SELECT DISTINCT song_id FROM playlist_songs;")
        defer { sqlite3_finalize(statement) }
        var ids = Set<Int64>()
        while sqlite3_step(statement) == SQLITE_ROW {
            ids.insert(sqlite3_column_int64(statement, 0))
        }
        return ids
    }

    public func playlistIDsContaining(songID: Int64) throws -> Set<Int64> {
        try queue.sync {
            let sql = "SELECT playlist_id FROM playlist_songs WHERE song_id = ?;"
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, songID)
            var ids = Set<Int64>()
            while sqlite3_step(statement) == SQLITE_ROW {
                ids.insert(sqlite3_column_int64(statement, 0))
            }
            return ids
        }
    }

    public func artists(limit: Int = 200) throws -> [StoredArtist] {
        try queue.sync { try artistsUnlocked(limit: limit) }
    }

    private func artistsUnlocked(limit: Int) throws -> [StoredArtist] {
        let sql = """
        SELECT a.id, a.name,
               COUNT(DISTINCT s.id) AS song_count,
               COALESCE(cat.cnt, 0) AS catalog_count,
               a.image_url, a.slug, a.catalog_synced_at, a.genre
        FROM artists a
        JOIN songs s ON s.artist_id = a.id
        LEFT JOIN (
          SELECT artist_id, COUNT(*) AS cnt FROM artist_catalog GROUP BY artist_id
        ) cat ON cat.artist_id = a.id
        GROUP BY a.id
        ORDER BY a.name COLLATE NOCASE ASC
        LIMIT ?;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        bind(statement, 1, Int64(limit))
        return mapArtists(statement)
    }

    /// Artists ordered by most recently opened song (`accessed_at`), capped for the home “Recentes” filter.
    public func recentArtists(limit: Int = 10) throws -> [StoredArtist] {
        try queue.sync { try recentArtistsUnlocked(limit: limit) }
    }

    private func recentArtistsUnlocked(limit: Int) throws -> [StoredArtist] {
        let sql = """
        SELECT a.id, a.name,
               COUNT(DISTINCT s.id) AS song_count,
               COALESCE(cat.cnt, 0) AS catalog_count,
               a.image_url, a.slug, a.catalog_synced_at, a.genre
        FROM artists a
        JOIN songs s ON s.artist_id = a.id
        LEFT JOIN (
          SELECT artist_id, COUNT(*) AS cnt FROM artist_catalog GROUP BY artist_id
        ) cat ON cat.artist_id = a.id
        GROUP BY a.id
        ORDER BY MAX(s.accessed_at) DESC, a.name COLLATE NOCASE ASC
        LIMIT ?;
        """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        bind(statement, 1, Int64(limit))
        return mapArtists(statement)
    }

    public func artist(named name: String) throws -> StoredArtist? {
        try queue.sync {
            let sql = """
            SELECT a.id, a.name,
                   COUNT(DISTINCT s.id) AS song_count,
                   (SELECT COUNT(*) FROM artist_catalog c WHERE c.artist_id = a.id) AS catalog_count,
                   a.image_url, a.slug, a.catalog_synced_at, a.genre
            FROM artists a
            LEFT JOIN songs s ON s.artist_id = a.id
            WHERE a.name = ? COLLATE NOCASE
            GROUP BY a.id
            LIMIT 1;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, name)
            guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
            return storedArtist(from: statement)
        }
    }

    public func artist(id: Int64) throws -> StoredArtist? {
        try queue.sync {
            let sql = """
            SELECT a.id, a.name,
                   COUNT(DISTINCT s.id) AS song_count,
                   (SELECT COUNT(*) FROM artist_catalog c WHERE c.artist_id = a.id) AS catalog_count,
                   a.image_url, a.slug, a.catalog_synced_at, a.genre
            FROM artists a
            LEFT JOIN songs s ON s.artist_id = a.id
            WHERE a.id = ?
            GROUP BY a.id
            LIMIT 1;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, id)
            guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
            return storedArtist(from: statement)
        }
    }

    public static let catalogTTL: TimeInterval = 7 * 24 * 60 * 60

    public func needsCatalogSync(artistID: Int64, ttl: TimeInterval = SongStore.catalogTTL) -> Bool {
        queue.sync {
            let sql = """
            SELECT a.catalog_synced_at,
                   (SELECT COUNT(*) FROM artist_catalog c WHERE c.artist_id = a.id) AS catalog_count
            FROM artists a
            WHERE a.id = ?
            LIMIT 1;
            """
            let statement = try? prepare(sql)
            defer { if let statement { sqlite3_finalize(statement) } }
            guard let statement else { return true }
            bind(statement, 1, artistID)
            guard sqlite3_step(statement) == SQLITE_ROW else { return true }
            let catalogCount = sqlite3_column_int64(statement, 1)
            if catalogCount == 0 { return true }
            if sqlite3_column_type(statement, 0) == SQLITE_NULL { return true }
            let synced = sqlite3_column_double(statement, 0)
            return Date().timeIntervalSince1970 - synced >= ttl
        }
    }

    public func replaceCatalog(artistID: Int64, slug: String, entries: [ArtistCatalogEntry]) throws {
        try queue.sync {
            try withTransaction {
                let stamp = Date().timeIntervalSince1970
                let updateArtist = try prepare("""
                UPDATE artists
                SET slug = ?, catalog_synced_at = ?
                WHERE id = ?;
                """)
                defer { sqlite3_finalize(updateArtist) }
                bind(updateArtist, 1, slug)
                bind(updateArtist, 2, stamp)
                bind(updateArtist, 3, artistID)
                guard sqlite3_step(updateArtist) == SQLITE_DONE else {
                    throw SongStoreError.stepFailed(errmsg())
                }

                let delete = try prepare("DELETE FROM artist_catalog WHERE artist_id = ?;")
                defer { sqlite3_finalize(delete) }
                bind(delete, 1, artistID)
                guard sqlite3_step(delete) == SQLITE_DONE else {
                    throw SongStoreError.stepFailed(errmsg())
                }

                let insert = try prepare("""
                INSERT INTO artist_catalog (
                  artist_id, title, title_normalized, source_url, sort_index, featured_rank, hits_week
                ) VALUES (?, ?, ?, ?, ?, ?, ?);
                """)
                defer { sqlite3_finalize(insert) }

                for entry in entries {
                    sqlite3_reset(insert)
                    sqlite3_clear_bindings(insert)
                    bind(insert, 1, artistID)
                    bind(insert, 2, entry.title)
                    bind(insert, 3, SearchText.fold(entry.title))
                    bind(insert, 4, entry.sourceURL.absoluteString)
                    bind(insert, 5, Int64(entry.sortIndex))
                    if let featuredRank = entry.featuredRank {
                        bind(insert, 6, Int64(featuredRank))
                    } else {
                        sqlite3_bind_null(insert, 6)
                    }
                    if let hitsWeek = entry.hitsWeek {
                        bind(insert, 7, Int64(hitsWeek))
                    } else {
                        sqlite3_bind_null(insert, 7)
                    }
                    guard sqlite3_step(insert) == SQLITE_DONE else {
                        throw SongStoreError.stepFailed(errmsg())
                    }
                }
            }
        }
    }

    /// Catalog ∪ downloaded songs for the artist page.
    public func songList(forArtistID artistID: Int64) throws -> [ArtistSongListItem] {
        try queue.sync {
            let catalogSQL = """
            SELECT title, source_url, sort_index, featured_rank, hits_week
            FROM artist_catalog
            WHERE artist_id = ?
            ORDER BY sort_index ASC, title COLLATE NOCASE ASC;
            """
            let catalogStatement = try prepare(catalogSQL)
            defer { sqlite3_finalize(catalogStatement) }
            bind(catalogStatement, 1, artistID)

            var catalog: [(title: String, url: String, index: Int, featuredRank: Int?, hitsWeek: Int?)] = []
            while sqlite3_step(catalogStatement) == SQLITE_ROW {
                let featuredRank: Int? = sqlite3_column_type(catalogStatement, 3) == SQLITE_NULL
                    ? nil
                    : Int(sqlite3_column_int(catalogStatement, 3))
                let hitsWeek: Int? = sqlite3_column_type(catalogStatement, 4) == SQLITE_NULL
                    ? nil
                    : Int(sqlite3_column_int(catalogStatement, 4))
                catalog.append((
                    columnText(catalogStatement, 0),
                    columnText(catalogStatement, 1),
                    Int(sqlite3_column_int(catalogStatement, 2)),
                    featuredRank,
                    hitsWeek
                ))
            }

            let songsSQL = """
            SELECT s.id, s.title, s.source_url, s.key_name, s.capo
            FROM songs s
            WHERE s.artist_id = ?
            ORDER BY s.title COLLATE NOCASE ASC;
            """
            let songsStatement = try prepare(songsSQL)
            defer { sqlite3_finalize(songsStatement) }
            bind(songsStatement, 1, artistID)

            var songsByURL: [String: (id: Int64, title: String, key: String, capo: Int)] = [:]
            var downloadedOrder: [String] = []
            while sqlite3_step(songsStatement) == SQLITE_ROW {
                let id = sqlite3_column_int64(songsStatement, 0)
                let title = columnText(songsStatement, 1)
                let url = columnText(songsStatement, 2)
                let key = SongKey.normalized(columnText(songsStatement, 3))
                let capo = Int(sqlite3_column_int(songsStatement, 4))
                songsByURL[url] = (id, title, key, capo)
                downloadedOrder.append(url)
            }

            if catalog.isEmpty {
                return downloadedOrder.compactMap { url in
                    guard let song = songsByURL[url], let sourceURL = URL(string: url) else { return nil }
                    return ArtistSongListItem(
                        title: TextUnescape.javaScriptString(song.title),
                        sourceURL: sourceURL,
                        storedSongID: song.id,
                        key: song.key,
                        capo: song.capo,
                        isDownloaded: true
                    )
                }
            }

            var usedURLs = Set<String>()
            var result: [ArtistSongListItem] = []
            for entry in catalog {
                usedURLs.insert(entry.url)
                let sourceURL = URL(string: entry.url) ?? URL(string: "https://www.cifraclub.com.br")!
                if let song = songsByURL[entry.url] {
                    result.append(
                        ArtistSongListItem(
                            title: TextUnescape.javaScriptString(song.title),
                            sourceURL: sourceURL,
                            storedSongID: song.id,
                            key: song.key,
                            capo: song.capo,
                            isDownloaded: true,
                            featuredRank: entry.featuredRank,
                            hitsWeek: entry.hitsWeek
                        )
                    )
                } else {
                    result.append(
                        ArtistSongListItem(
                            title: TextUnescape.javaScriptString(entry.title),
                            sourceURL: sourceURL,
                            storedSongID: nil,
                            isDownloaded: false,
                            featuredRank: entry.featuredRank,
                            hitsWeek: entry.hitsWeek
                        )
                    )
                }
            }

            // Local songs not present in catalog (rare URL mismatch) still appear.
            for url in downloadedOrder where !usedURLs.contains(url) {
                guard let song = songsByURL[url], let sourceURL = URL(string: url) else { continue }
                result.append(
                    ArtistSongListItem(
                        title: TextUnescape.javaScriptString(song.title),
                        sourceURL: sourceURL,
                        storedSongID: song.id,
                        key: song.key,
                        capo: song.capo,
                        isDownloaded: true
                    )
                )
            }
            return result
        }
    }

    public func updateArtistImage(artistID: Int64, imageURL: URL) throws {
        try queue.sync {
            let sql = "UPDATE artists SET image_url = ? WHERE id = ?;"
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, imageURL.absoluteString)
            bind(statement, 2, artistID)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    public func updateArtistGenre(artistID: Int64, genre: String) throws {
        try queue.sync {
            let sql = "UPDATE artists SET genre = ? WHERE id = ?;"
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, genre)
            bind(statement, 2, artistID)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    public func songs(forArtistID artistID: Int64) throws -> [StoredSongSummary] {
        try queue.sync {
            let sql = """
            SELECT s.id, s.external_id, s.title, s.artist_id, a.name, s.source_url, s.key_name, s.capo, s.accessed_at
            FROM songs s
            JOIN artists a ON a.id = s.artist_id
            WHERE s.artist_id = ?
            ORDER BY s.title COLLATE NOCASE ASC;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, artistID)
            return mapSongSummaries(statement)
        }
    }

    /// Spotlight search. Caps keep short prefixes from flooding the UI while typing.
    public func search(
        _ query: String,
        artistLimit: Int = 5,
        songLimit: Int = 8
    ) throws -> LibrarySearchResults {
        try queue.sync {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return LibrarySearchResults(artists: [], songs: [])
            }

            let folded = SearchText.fold(trimmed)
            // One-character prefixes match half the catalog — wait for a real stub.
            guard folded.count >= 2 else {
                return LibrarySearchResults(artists: [], songs: [])
            }

            let escaped = escapeLIKE(folded)
            let contains = "%\(escaped)%"
            let prefix = "\(escaped)%"
            let safeArtistLimit = max(1, artistLimit)
            let safeSongLimit = max(1, songLimit)

            // Accent-insensitive match via *_normalized columns.
            // Artists with catalog-only entries (no downloads yet) still appear.
            let artistSQL = """
            SELECT a.id, a.name,
                   (SELECT COUNT(*) FROM songs s WHERE s.artist_id = a.id) AS song_count,
                   (SELECT COUNT(*) FROM artist_catalog c WHERE c.artist_id = a.id) AS catalog_count,
                   a.image_url, a.slug, a.catalog_synced_at, a.genre
            FROM artists a
            WHERE a.name_normalized LIKE ? ESCAPE '\\'
              AND (
                EXISTS (SELECT 1 FROM songs s WHERE s.artist_id = a.id)
                OR EXISTS (SELECT 1 FROM artist_catalog c WHERE c.artist_id = a.id)
              )
            ORDER BY
              CASE WHEN a.name_normalized LIKE ? ESCAPE '\\' THEN 0 ELSE 1 END,
              a.name COLLATE NOCASE ASC
            LIMIT ?;
            """
            let artistStatement = try prepare(artistSQL)
            defer { sqlite3_finalize(artistStatement) }
            bind(artistStatement, 1, contains)
            bind(artistStatement, 2, prefix)
            bind(artistStatement, 3, Int64(safeArtistLimit))

            var artists: [StoredArtist] = []
            while sqlite3_step(artistStatement) == SQLITE_ROW {
                artists.append(storedArtist(from: artistStatement))
            }

            // Title hits first. Artist-name matches only for longer queries so typing
            // "ca…" doesn't dump every song by Caetano into the song list.
            let matchArtistName = folded.count >= 3
            let songSQL: String
            if matchArtistName {
                songSQL = """
                SELECT * FROM (
                  SELECT
                    s.id AS song_id,
                    s.title AS title,
                    s.artist_id AS artist_id,
                    a.name AS artist_name,
                    s.source_url AS source_url,
                    s.key_name AS key_name,
                    s.capo AS capo,
                    CASE
                      WHEN s.title_normalized LIKE ? ESCAPE '\\' THEN 0
                      WHEN s.title_normalized LIKE ? ESCAPE '\\' THEN 1
                      ELSE 2
                    END AS rank
                  FROM songs s
                  JOIN artists a ON a.id = s.artist_id
                  WHERE s.title_normalized LIKE ? ESCAPE '\\'
                     OR a.name_normalized LIKE ? ESCAPE '\\'

                  UNION ALL

                  SELECT
                    NULL AS song_id,
                    c.title AS title,
                    c.artist_id AS artist_id,
                    a.name AS artist_name,
                    c.source_url AS source_url,
                    '' AS key_name,
                    0 AS capo,
                    CASE
                      WHEN c.title_normalized LIKE ? ESCAPE '\\' THEN 0
                      ELSE 1
                    END AS rank
                  FROM artist_catalog c
                  JOIN artists a ON a.id = c.artist_id
                  WHERE c.title_normalized LIKE ? ESCAPE '\\'
                    AND NOT EXISTS (
                      SELECT 1 FROM songs s WHERE s.source_url = c.source_url
                    )
                )
                ORDER BY rank ASC, title COLLATE NOCASE ASC
                LIMIT ?;
                """
            } else {
                songSQL = """
                SELECT * FROM (
                  SELECT
                    s.id AS song_id,
                    s.title AS title,
                    s.artist_id AS artist_id,
                    a.name AS artist_name,
                    s.source_url AS source_url,
                    s.key_name AS key_name,
                    s.capo AS capo,
                    CASE
                      WHEN s.title_normalized LIKE ? ESCAPE '\\' THEN 0
                      ELSE 1
                    END AS rank
                  FROM songs s
                  JOIN artists a ON a.id = s.artist_id
                  WHERE s.title_normalized LIKE ? ESCAPE '\\'

                  UNION ALL

                  SELECT
                    NULL AS song_id,
                    c.title AS title,
                    c.artist_id AS artist_id,
                    a.name AS artist_name,
                    c.source_url AS source_url,
                    '' AS key_name,
                    0 AS capo,
                    CASE
                      WHEN c.title_normalized LIKE ? ESCAPE '\\' THEN 0
                      ELSE 1
                    END AS rank
                  FROM artist_catalog c
                  JOIN artists a ON a.id = c.artist_id
                  WHERE c.title_normalized LIKE ? ESCAPE '\\'
                    AND NOT EXISTS (
                      SELECT 1 FROM songs s WHERE s.source_url = c.source_url
                    )
                )
                ORDER BY rank ASC, title COLLATE NOCASE ASC
                LIMIT ?;
                """
            }

            let songStatement = try prepare(songSQL)
            defer { sqlite3_finalize(songStatement) }
            if matchArtistName {
                bind(songStatement, 1, prefix)
                bind(songStatement, 2, contains)
                bind(songStatement, 3, contains)
                bind(songStatement, 4, contains)
                bind(songStatement, 5, prefix)
                bind(songStatement, 6, contains)
                bind(songStatement, 7, Int64(safeSongLimit))
            } else {
                bind(songStatement, 1, prefix)
                bind(songStatement, 2, contains)
                bind(songStatement, 3, prefix)
                bind(songStatement, 4, contains)
                bind(songStatement, 5, Int64(safeSongLimit))
            }

            return LibrarySearchResults(artists: artists, songs: mapSearchSongs(songStatement))
        }
    }

    private func escapeLIKE(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    // MARK: - Private

    private func migrate() throws {
        try execute("""
        CREATE TABLE IF NOT EXISTS artists (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          name_normalized TEXT NOT NULL UNIQUE
        );
        """)
        try execute("""
        CREATE TABLE IF NOT EXISTS songs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          external_id TEXT NOT NULL,
          artist_id INTEGER NOT NULL REFERENCES artists(id) ON DELETE CASCADE,
          title TEXT NOT NULL,
          source_url TEXT NOT NULL UNIQUE,
          key_name TEXT NOT NULL DEFAULT '',
          capo INTEGER NOT NULL DEFAULT 0,
          tuning TEXT NOT NULL DEFAULT '',
          payload_json TEXT NOT NULL,
          accessed_at REAL NOT NULL,
          created_at REAL NOT NULL
        );
        """)
        try execute("CREATE INDEX IF NOT EXISTS idx_songs_accessed ON songs(accessed_at DESC);")
        try execute("CREATE INDEX IF NOT EXISTS idx_songs_artist ON songs(artist_id);")
        try execute("CREATE INDEX IF NOT EXISTS idx_songs_title ON songs(title);")
        try ensureTitleNormalizedColumn()
        try ensureArtistImageURLColumn()
        try ensureArtistCatalogColumns()
        try execute("""
        CREATE TABLE IF NOT EXISTS artist_catalog (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          artist_id INTEGER NOT NULL REFERENCES artists(id) ON DELETE CASCADE,
          title TEXT NOT NULL,
          title_normalized TEXT NOT NULL,
          source_url TEXT NOT NULL UNIQUE,
          sort_index INTEGER NOT NULL DEFAULT 0
        );
        """)
        try execute("CREATE INDEX IF NOT EXISTS idx_artist_catalog_artist ON artist_catalog(artist_id);")
        try execute("CREATE INDEX IF NOT EXISTS idx_artist_catalog_title_normalized ON artist_catalog(title_normalized);")
        try ensureArtistCatalogEntryColumns()
        try execute("""
        CREATE TABLE IF NOT EXISTS song_prefs (
          song_id INTEGER PRIMARY KEY REFERENCES songs(id) ON DELETE CASCADE,
          transpose INTEGER NOT NULL DEFAULT 0,
          column_count INTEGER NOT NULL DEFAULT 2,
          font_size REAL NOT NULL DEFAULT 15,
          instrument INTEGER NOT NULL DEFAULT 1,
          hide_tablature INTEGER NOT NULL DEFAULT 0,
          content_mode TEXT NOT NULL DEFAULT 'full',
          scroll_mode TEXT NOT NULL DEFAULT 'pages',
          scroll_speed REAL NOT NULL DEFAULT 1.0,
          metronome_bpm INTEGER NOT NULL DEFAULT 90
        );
        """)
        try execute("""
        CREATE TABLE IF NOT EXISTS playlists (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          created_at REAL NOT NULL,
          updated_at REAL NOT NULL
        );
        """)
        try execute("""
        CREATE TABLE IF NOT EXISTS playlist_songs (
          playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
          song_id INTEGER NOT NULL REFERENCES songs(id) ON DELETE CASCADE,
          sort_index INTEGER NOT NULL DEFAULT 0,
          added_at REAL NOT NULL,
          PRIMARY KEY (playlist_id, song_id)
        );
        """)
        try execute("CREATE INDEX IF NOT EXISTS idx_playlist_songs_playlist ON playlist_songs(playlist_id);")
        try execute("CREATE INDEX IF NOT EXISTS idx_playlist_songs_song ON playlist_songs(song_id);")
        try execute("""
        CREATE TABLE IF NOT EXISTS song_favorites (
          song_id INTEGER PRIMARY KEY REFERENCES songs(id) ON DELETE CASCADE,
          added_at REAL NOT NULL
        );
        """)
        try execute("""
        CREATE TABLE IF NOT EXISTS song_notes (
          song_id INTEGER PRIMARY KEY REFERENCES songs(id) ON DELETE CASCADE,
          text TEXT NOT NULL,
          updated_at REAL NOT NULL
        );
        """)

        let version = readUserVersion()
        if version < Self.schemaUserVersion {
            // One-shot: decode every payload and rewrite search columns. Must not run on every launch.
            try withTransaction {
                try repairEscapedText()
                try rebuildSearchNormalization()
                try purgeInvalidArtists()
            }
            didRunLegacyTextRepair = true
            try setUserVersion(Self.schemaUserVersion)
        }
    }

    func schemaUserVersion() -> Int32 {
        queue.sync { readUserVersion() }
    }

    private func ensureArtistCatalogColumns() throws {
        let info = try prepare("PRAGMA table_info(artists);")
        defer { sqlite3_finalize(info) }
        var columns = Set<String>()
        while sqlite3_step(info) == SQLITE_ROW {
            columns.insert(columnText(info, 1))
        }
        if !columns.contains("slug") {
            try execute("ALTER TABLE artists ADD COLUMN slug TEXT;")
        }
        if !columns.contains("catalog_synced_at") {
            try execute("ALTER TABLE artists ADD COLUMN catalog_synced_at REAL;")
        }
        if !columns.contains("genre") {
            try execute("ALTER TABLE artists ADD COLUMN genre TEXT;")
        }
    }

    private func ensureArtistCatalogEntryColumns() throws {
        let info = try prepare("PRAGMA table_info(artist_catalog);")
        defer { sqlite3_finalize(info) }
        var columns = Set<String>()
        while sqlite3_step(info) == SQLITE_ROW {
            columns.insert(columnText(info, 1))
        }
        if !columns.contains("featured_rank") {
            try execute("ALTER TABLE artist_catalog ADD COLUMN featured_rank INTEGER;")
            try execute("UPDATE artists SET catalog_synced_at = NULL;")
        }
        if !columns.contains("hits_week") {
            try execute("ALTER TABLE artist_catalog ADD COLUMN hits_week INTEGER;")
        }
    }

    private func ensureTitleNormalizedColumn() throws {
        let info = try prepare("PRAGMA table_info(songs);")
        defer { sqlite3_finalize(info) }
        var hasColumn = false
        while sqlite3_step(info) == SQLITE_ROW {
            if columnText(info, 1) == "title_normalized" {
                hasColumn = true
                break
            }
        }
        if !hasColumn {
            try execute("ALTER TABLE songs ADD COLUMN title_normalized TEXT NOT NULL DEFAULT '';")
        }
        try execute("CREATE INDEX IF NOT EXISTS idx_songs_title_normalized ON songs(title_normalized);")
        try execute("CREATE INDEX IF NOT EXISTS idx_artists_name_normalized ON artists(name_normalized);")
    }

    private func ensureArtistImageURLColumn() throws {
        let info = try prepare("PRAGMA table_info(artists);")
        defer { sqlite3_finalize(info) }
        var hasColumn = false
        while sqlite3_step(info) == SQLITE_ROW {
            if columnText(info, 1) == "image_url" {
                hasColumn = true
                break
            }
        }
        if !hasColumn {
            try execute("ALTER TABLE artists ADD COLUMN image_url TEXT;")
        }
    }

    private func rebuildSearchNormalization() throws {
        let artists = try prepare("SELECT id, name FROM artists;")
        defer { sqlite3_finalize(artists) }
        var artistRows: [(Int64, String)] = []
        while sqlite3_step(artists) == SQLITE_ROW {
            artistRows.append((sqlite3_column_int64(artists, 0), columnText(artists, 1)))
        }
        for (id, name) in artistRows {
            let update = try prepare("UPDATE artists SET name_normalized = ? WHERE id = ?;")
            defer { sqlite3_finalize(update) }
            bind(update, 1, SearchText.fold(name))
            bind(update, 2, id)
            guard sqlite3_step(update) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }

        let songs = try prepare("SELECT id, title FROM songs;")
        defer { sqlite3_finalize(songs) }
        var songRows: [(Int64, String)] = []
        while sqlite3_step(songs) == SQLITE_ROW {
            songRows.append((sqlite3_column_int64(songs, 0), columnText(songs, 1)))
        }
        for (id, title) in songRows {
            let update = try prepare("UPDATE songs SET title_normalized = ? WHERE id = ?;")
            defer { sqlite3_finalize(update) }
            bind(update, 1, SearchText.fold(title))
            bind(update, 2, id)
            guard sqlite3_step(update) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }
    }

    private func purgeInvalidArtists() throws {
        let select = try prepare("SELECT id, name FROM artists;")
        defer { sqlite3_finalize(select) }
        var invalidIDs: [Int64] = []
        while sqlite3_step(select) == SQLITE_ROW {
            let id = sqlite3_column_int64(select, 0)
            let name = columnText(select, 1)
            if !SearchText.isPlausibleArtistName(name) {
                invalidIDs.append(id)
            }
        }
        for id in invalidIDs {
            // Only drop artists that have no songs left attached.
            let countSQL = try prepare("SELECT COUNT(*) FROM songs WHERE artist_id = ?;")
            defer { sqlite3_finalize(countSQL) }
            bind(countSQL, 1, id)
            guard sqlite3_step(countSQL) == SQLITE_ROW else { continue }
            if sqlite3_column_int64(countSQL, 0) == 0 {
                let delete = try prepare("DELETE FROM artists WHERE id = ?;")
                defer { sqlite3_finalize(delete) }
                bind(delete, 1, id)
                _ = sqlite3_step(delete)
            }
        }
    }

    /// Fixes titles, artists, and lyrics previously saved with JS/HTML escapes (`\u0027`, `&#x27;`).
    private func repairEscapedText() throws {
        let select = try prepare("SELECT id, title, payload_json FROM songs;")
        defer { sqlite3_finalize(select) }

        var repairs: [(id: Int64, title: String, payload: String)] = []
        while sqlite3_step(select) == SQLITE_ROW {
            let id = sqlite3_column_int64(select, 0)
            let title = columnText(select, 1)
            let payload = columnText(select, 2)

            let fixedTitle = TextUnescape.displayString(title)
            var fixedPayload = payload
            var changed = fixedTitle != title

            if let data = payload.data(using: .utf8),
               let decoded = try? decoder.decode(SongDocument.self, from: data)
            {
                let song = normalized(decoded)
                if song != decoded {
                    if let encoded = try? encoder.encode(song),
                       let json = String(data: encoded, encoding: .utf8)
                    {
                        fixedPayload = json
                        changed = true
                    }
                }
            }

            if changed {
                repairs.append((id, fixedTitle, fixedPayload))
            }
        }

        for item in repairs {
            let update = try prepare("""
            UPDATE songs
            SET title = ?, title_normalized = ?, payload_json = ?
            WHERE id = ?;
            """)
            defer { sqlite3_finalize(update) }
            bind(update, 1, item.title)
            bind(update, 2, SearchText.fold(item.title))
            bind(update, 3, item.payload)
            bind(update, 4, item.id)
            guard sqlite3_step(update) == SQLITE_DONE else {
                throw SongStoreError.stepFailed(errmsg())
            }
        }

        let artistSelect = try prepare("SELECT id, name FROM artists;")
        defer { sqlite3_finalize(artistSelect) }
        var artistRepairs: [(id: Int64, name: String)] = []
        while sqlite3_step(artistSelect) == SQLITE_ROW {
            let id = sqlite3_column_int64(artistSelect, 0)
            let name = columnText(artistSelect, 1)
            let fixed = TextUnescape.displayString(name)
            if fixed != name {
                artistRepairs.append((id, fixed))
            }
        }
        for item in artistRepairs {
            let update = try prepare("""
            UPDATE artists
            SET name = ?, name_normalized = ?
            WHERE id = ?;
            """)
            defer { sqlite3_finalize(update) }
            bind(update, 1, item.name)
            bind(update, 2, SearchText.fold(item.name))
            bind(update, 3, item.id)
            _ = sqlite3_step(update)
        }
    }

    private func normalized(_ song: SongDocument) -> SongDocument {
        let title = TextUnescape.displayString(song.title)
        let artist = TextUnescape.displayString(song.artist)
        let tokens = song.tokens.map(unescapedToken)
        guard title != song.title || artist != song.artist || tokens != song.tokens else {
            return song
        }
        return SongDocument(
            id: song.id,
            title: title,
            artist: artist,
            key: SongKey.normalized(song.key),
            capo: song.capo,
            tuning: song.tuning,
            sourceURL: song.sourceURL,
            tokens: tokens,
            chords: song.chords
        )
    }

    private func unescapedToken(_ token: CifraToken) -> CifraToken {
        switch token.kind {
        case .text(let value):
            return CifraToken(kind: .text(TextUnescape.displayString(value)))
        case .tablatureText(let value):
            return CifraToken(kind: .tablatureText(TextUnescape.displayString(value)))
        case .chord(let value):
            return CifraToken(kind: .chord(TextUnescape.displayString(value)))
        case .tablatureChord(let value):
            return CifraToken(kind: .tablatureChord(TextUnescape.displayString(value)))
        case .lineBreak:
            return token
        }
    }

    private func upsertArtist(named name: String, imageURL: URL?, slug: String?) throws -> Int64 {
        let display: String
        if SearchText.isPlausibleArtistName(name) {
            display = name.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            display = "Artista desconhecido"
        }
        let normalized = SearchText.fold(display)
        let image = imageURL?.absoluteString

        let insert = try prepare("""
        INSERT INTO artists (name, name_normalized, image_url, slug)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(name_normalized) DO UPDATE SET
          name = excluded.name,
          image_url = COALESCE(excluded.image_url, artists.image_url),
          slug = COALESCE(excluded.slug, artists.slug)
        RETURNING id;
        """)
        defer { sqlite3_finalize(insert) }
        bind(insert, 1, display)
        bind(insert, 2, normalized)
        if let image {
            bind(insert, 3, image)
        } else {
            sqlite3_bind_null(insert, 3)
        }
        if let slug, !slug.isEmpty {
            bind(insert, 4, slug)
        } else {
            sqlite3_bind_null(insert, 4)
        }

        guard sqlite3_step(insert) == SQLITE_ROW else {
            throw SongStoreError.stepFailed(errmsg())
        }
        return sqlite3_column_int64(insert, 0)
    }

    private func storedArtist(from statement: OpaquePointer?) -> StoredArtist {
        let imageText = columnText(statement, 4)
        let slugText = columnText(statement, 5)
        let syncedAt: Date?
        if sqlite3_column_type(statement, 6) == SQLITE_NULL {
            syncedAt = nil
        } else {
            syncedAt = Date(timeIntervalSince1970: sqlite3_column_double(statement, 6))
        }
        let genreText = columnText(statement, 7)
        return StoredArtist(
            id: sqlite3_column_int64(statement, 0),
            name: columnText(statement, 1),
            songCount: Int(sqlite3_column_int(statement, 2)),
            catalogCount: Int(sqlite3_column_int(statement, 3)),
            imageURL: imageText.isEmpty ? nil : URL(string: imageText),
            slug: slugText.isEmpty ? nil : slugText,
            catalogSyncedAt: syncedAt,
            genre: genreText.isEmpty ? nil : genreText
        )
    }

    private func mapSongSummaries(_ statement: OpaquePointer?) -> [StoredSongSummary] {
        var result: [StoredSongSummary] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let urlString = columnText(statement, 5)
            result.append(
                StoredSongSummary(
                    id: sqlite3_column_int64(statement, 0),
                    externalID: columnText(statement, 1),
                    title: TextUnescape.javaScriptString(columnText(statement, 2)),
                    artistID: sqlite3_column_int64(statement, 3),
                    artistName: TextUnescape.javaScriptString(columnText(statement, 4)),
                    sourceURL: URL(string: urlString) ?? URL(string: "https://www.cifraclub.com.br")!,
                    key: SongKey.normalized(columnText(statement, 6)),
                    capo: Int(sqlite3_column_int(statement, 7)),
                    accessedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 8))
                )
            )
        }
        return result
    }

    private func mapPlaylists(_ statement: OpaquePointer?) -> [StoredPlaylist] {
        var result: [StoredPlaylist] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(
                StoredPlaylist(
                    id: sqlite3_column_int64(statement, 0),
                    name: columnText(statement, 1),
                    songCount: Int(sqlite3_column_int(statement, 4)),
                    createdAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 2)),
                    updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 3))
                )
            )
        }
        return result
    }

    private func mapSearchSongs(_ statement: OpaquePointer?) -> [LibrarySearchSong] {
        var result: [LibrarySearchSong] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let urlString = columnText(statement, 4)
            let storedID: Int64? = sqlite3_column_type(statement, 0) == SQLITE_NULL
                ? nil
                : sqlite3_column_int64(statement, 0)
            result.append(
                LibrarySearchSong(
                    storedSongID: storedID,
                    title: TextUnescape.javaScriptString(columnText(statement, 1)),
                    artistID: sqlite3_column_int64(statement, 2),
                    artistName: TextUnescape.javaScriptString(columnText(statement, 3)),
                    sourceURL: URL(string: urlString) ?? URL(string: "https://www.cifraclub.com.br")!,
                    key: SongKey.normalized(columnText(statement, 5)),
                    capo: Int(sqlite3_column_int(statement, 6))
                )
            )
        }
        return result
    }

    private func mapArtists(_ statement: OpaquePointer?) -> [StoredArtist] {
        var result: [StoredArtist] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(storedArtist(from: statement))
        }
        return result
    }

    private func withTransaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE;")
        do {
            try body()
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    private func readUserVersion() -> Int32 {
        guard let statement = try? prepare("PRAGMA user_version;") else { return 0 }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return sqlite3_column_int(statement, 0)
    }

    private func setUserVersion(_ version: Int32) throws {
        try execute("PRAGMA user_version = \(version);")
    }

    private func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errorMessage) != SQLITE_OK {
            let message = errorMessage.map { String(cString: $0) } ?? errmsg()
            sqlite3_free(errorMessage)
            throw SongStoreError.prepareFailed(message)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw SongStoreError.prepareFailed(errmsg())
        }
        return statement
    }

    private func bind(_ statement: OpaquePointer?, _ index: Int32, _ value: String) {
        _ = value.withCString { pointer in
            sqlite3_bind_text(statement, index, pointer, -1, sqliteTransient)
        }
    }

    private func bind(_ statement: OpaquePointer?, _ index: Int32, _ value: Int64) {
        sqlite3_bind_int64(statement, index, value)
    }

    private func bind(_ statement: OpaquePointer?, _ index: Int32, _ value: Double) {
        sqlite3_bind_double(statement, index, value)
    }

    private func columnText(_ statement: OpaquePointer?, _ index: Int32) -> String {
        guard let cString = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: cString)
    }

    private func errmsg() -> String {
        guard let db else { return "no database" }
        return String(cString: sqlite3_errmsg(db))
    }
}
