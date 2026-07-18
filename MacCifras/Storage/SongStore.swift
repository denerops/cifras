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
    private var db: OpaquePointer?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let queue = DispatchQueue(label: "br.com.maccifras.songstore")
    /// Matches SQLite's SQLITE_TRANSIENT destructor.
    private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public init(databaseURL: URL? = nil) throws {
        let url = try databaseURL ?? Self.defaultDatabaseURL()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        var handle: OpaquePointer?
        if sqlite3_open(url.path, &handle) != SQLITE_OK {
            let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            throw SongStoreError.openFailed(message)
        }
        db = handle
        try execute("PRAGMA foreign_keys = ON;")
        try migrate()
        try repairEscapedText()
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

    public func upsert(song: SongDocument, artistImageURL: URL? = nil) throws -> StoredSongSummary {
        try queue.sync {
            guard let payload = try? encoder.encode(song),
                  let payloadJSON = String(data: payload, encoding: .utf8)
            else {
                throw SongStoreError.encodeFailed
            }

            let now = Date().timeIntervalSince1970
            let artistID = try upsertArtist(named: song.artist, imageURL: artistImageURL)
            let sourceURL = song.sourceURL.absoluteString
            let titleNormalized = SearchText.fold(song.title)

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
              accessed_at = excluded.accessed_at
            RETURNING id, external_id, title, artist_id, source_url, key_name, capo, accessed_at;
            """

            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }

            bind(statement, 1, song.id)
            bind(statement, 2, artistID)
            bind(statement, 3, song.title)
            bind(statement, 4, titleNormalized)
            bind(statement, 5, sourceURL)
            bind(statement, 6, song.key)
            bind(statement, 7, Int64(song.capo))
            bind(statement, 8, song.tuning)
            bind(statement, 9, payloadJSON)
            bind(statement, 10, now)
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
                key: columnText(statement, 5),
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

    public func recentSongs(limit: Int = 30) throws -> [StoredSongSummary] {
        try queue.sync {
            let sql = """
            SELECT s.id, s.external_id, s.title, s.artist_id, a.name, s.source_url, s.key_name, s.capo, s.accessed_at
            FROM songs s
            JOIN artists a ON a.id = s.artist_id
            ORDER BY s.accessed_at DESC
            LIMIT ?;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, Int64(limit))
            return mapSongSummaries(statement)
        }
    }

    public func artists(limit: Int = 200) throws -> [StoredArtist] {
        try queue.sync {
            let sql = """
            SELECT a.id, a.name, COUNT(s.id) AS song_count, a.image_url
            FROM artists a
            JOIN songs s ON s.artist_id = a.id
            GROUP BY a.id
            ORDER BY a.name COLLATE NOCASE ASC
            LIMIT ?;
            """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            bind(statement, 1, Int64(limit))

            var result: [StoredArtist] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                result.append(storedArtist(from: statement))
            }
            return result
        }
    }

    public func artist(named name: String) throws -> StoredArtist? {
        try queue.sync {
            let sql = """
            SELECT a.id, a.name, COUNT(s.id) AS song_count, a.image_url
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

    public func search(_ query: String, limit: Int = 50) throws -> LibrarySearchResults {
        try queue.sync {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return LibrarySearchResults(artists: [], songs: [])
            }

            let folded = SearchText.fold(trimmed)
            let escaped = escapeLIKE(folded)
            let contains = "%\(escaped)%"
            let prefix = "\(escaped)%"

            // Accent-insensitive match via *_normalized columns.
            let artistSQL = """
            SELECT a.id, a.name, COUNT(s.id) AS song_count, a.image_url
            FROM artists a
            JOIN songs s ON s.artist_id = a.id
            WHERE a.name_normalized LIKE ? ESCAPE '\\'
            GROUP BY a.id
            ORDER BY
              CASE WHEN a.name_normalized LIKE ? ESCAPE '\\' THEN 0 ELSE 1 END,
              a.name COLLATE NOCASE ASC
            LIMIT ?;
            """
            let artistStatement = try prepare(artistSQL)
            defer { sqlite3_finalize(artistStatement) }
            bind(artistStatement, 1, contains)
            bind(artistStatement, 2, prefix)
            bind(artistStatement, 3, Int64(limit))

            var artists: [StoredArtist] = []
            while sqlite3_step(artistStatement) == SQLITE_ROW {
                artists.append(storedArtist(from: artistStatement))
            }

            // Title hits rank first; artist-name hits still included.
            let songSQL = """
            SELECT s.id, s.external_id, s.title, s.artist_id, a.name, s.source_url, s.key_name, s.capo, s.accessed_at
            FROM songs s
            JOIN artists a ON a.id = s.artist_id
            WHERE s.title_normalized LIKE ? ESCAPE '\\'
               OR a.name_normalized LIKE ? ESCAPE '\\'
            ORDER BY
              CASE
                WHEN s.title_normalized LIKE ? ESCAPE '\\' THEN 0
                WHEN s.title_normalized LIKE ? ESCAPE '\\' THEN 1
                ELSE 2
              END,
              s.title COLLATE NOCASE ASC
            LIMIT ?;
            """
            let songStatement = try prepare(songSQL)
            defer { sqlite3_finalize(songStatement) }
            bind(songStatement, 1, contains)
            bind(songStatement, 2, contains)
            bind(songStatement, 3, prefix)
            bind(songStatement, 4, contains)
            bind(songStatement, 5, Int64(limit))

            return LibrarySearchResults(artists: artists, songs: mapSongSummaries(songStatement))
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
        try rebuildSearchNormalization()
        try purgeInvalidArtists()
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

    /// Fixes titles/artists previously saved with literal `\u0027` escapes.
    private func repairEscapedText() throws {
        let select = try prepare("SELECT id, title, payload_json FROM songs;")
        defer { sqlite3_finalize(select) }

        var repairs: [(id: Int64, title: String, payload: String)] = []
        while sqlite3_step(select) == SQLITE_ROW {
            let id = sqlite3_column_int64(select, 0)
            let title = columnText(select, 1)
            let payload = columnText(select, 2)

            let fixedTitle = TextUnescape.javaScriptString(title)
            var fixedPayload = payload
            var changed = fixedTitle != title

            if let data = payload.data(using: .utf8),
               let decoded = try? decoder.decode(SongDocument.self, from: data)
            {
                let song = normalized(decoded)
                if song.title != decoded.title || song.artist != decoded.artist {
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
            let update = try prepare("UPDATE songs SET title = ?, payload_json = ? WHERE id = ?;")
            defer { sqlite3_finalize(update) }
            bind(update, 1, item.title)
            bind(update, 2, item.payload)
            bind(update, 3, item.id)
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
            let fixed = TextUnescape.javaScriptString(name)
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
        let title = TextUnescape.javaScriptString(song.title)
        let artist = TextUnescape.javaScriptString(song.artist)
        guard title != song.title || artist != song.artist else { return song }
        return SongDocument(
            id: song.id,
            title: title,
            artist: artist,
            key: song.key,
            capo: song.capo,
            tuning: song.tuning,
            sourceURL: song.sourceURL,
            tokens: song.tokens,
            chords: song.chords
        )
    }

    private func upsertArtist(named name: String, imageURL: URL?) throws -> Int64 {
        let display: String
        if SearchText.isPlausibleArtistName(name) {
            display = name.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            display = "Artista desconhecido"
        }
        let normalized = SearchText.fold(display)
        let image = imageURL?.absoluteString

        let insert = try prepare("""
        INSERT INTO artists (name, name_normalized, image_url)
        VALUES (?, ?, ?)
        ON CONFLICT(name_normalized) DO UPDATE SET
          name = excluded.name,
          image_url = COALESCE(excluded.image_url, artists.image_url)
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

        guard sqlite3_step(insert) == SQLITE_ROW else {
            throw SongStoreError.stepFailed(errmsg())
        }
        return sqlite3_column_int64(insert, 0)
    }

    private func storedArtist(from statement: OpaquePointer?) -> StoredArtist {
        let imageText = columnText(statement, 3)
        return StoredArtist(
            id: sqlite3_column_int64(statement, 0),
            name: columnText(statement, 1),
            songCount: Int(sqlite3_column_int(statement, 2)),
            imageURL: imageText.isEmpty ? nil : URL(string: imageText)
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
                    key: columnText(statement, 6),
                    capo: Int(sqlite3_column_int(statement, 7)),
                    accessedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 8))
                )
            )
        }
        return result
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
