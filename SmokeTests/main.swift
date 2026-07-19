import Foundation
import MacCifrasCore

@main
struct SmokeTests {
    static func main() async {
        var failures = 0

        func check(_ name: String, _ condition: @autoclosure () -> Bool) {
            if condition() {
                print("PASS \(name)")
            } else {
                print("FAIL \(name)")
                failures += 1
            }
        }

        // Transpose / unescape
        check("transpose Em7 +2", Transpose.chord("Em7", by: 2) == "F#m7")
        check("transpose slash", Transpose.chord("D11/F#", by: 2) == "E11/G#")
        check(
            "unescape apostrophe",
            TextUnescape.javaScriptString("Don\\u0027t Look Back In Anger") == "Don't Look Back In Anger"
        )

        do {
            let sample = """
            [Intro] <b>C</b>  <b>G</b>

            [Primeira Parte]

              <b>C</b>
            Slip inside
            """
            let tokens = CifraClubParser().tokenizeCifra(sample)
            let breaks = tokens.filter {
                if case .lineBreak = $0.kind { return true }
                return false
            }.count
            check("tokenize line breaks", breaks >= 3)
        }

        // URL normalize
        do {
            let url = try CifraClubClient.normalizeURL(
                from: "https://www.cifraclub.com.br/oasis/wonderwall/#tabs=false"
            )
            check("strip fragment", url.absoluteString == "https://www.cifraclub.com.br/oasis/wonderwall/")
        } catch {
            print("FAIL strip fragment \(error)")
            failures += 1
        }

        // Parser fixture
        var wonderwall: SongDocument?
        do {
            let fixtureURL = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("MacCifrasTests/Fixtures/wonderwall.html")
            let html = try String(contentsOf: fixtureURL, encoding: .utf8)
            let song = try CifraClubParser().parse(
                html: html,
                sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!
            )
            wonderwall = song
            check("title", song.title == "Wonderwall")
            check("artist", song.artist == "Oasis")
        } catch {
            print("FAIL fixture parse \(error)")
            failures += 1
        }

        // SQLite library
        do {
            let dbURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("mac-cifras-smoke-\(UUID().uuidString).sqlite")
            defer { try? FileManager.default.removeItem(at: dbURL) }

            let store = try SongStore(databaseURL: dbURL)
            guard let song = wonderwall else {
                check("sqlite skipped without fixture", false)
                throw SongStoreError.notFound
            }

            let saved = try store.upsert(song: song)
            check("sqlite upsert id", saved.id > 0)
            check("sqlite upsert artist", saved.artistName == "Oasis")

            let loaded = try store.loadSong(id: saved.id)
            check("sqlite load title", loaded.title == "Wonderwall")

            _ = try store.upsert(song: song)
            let recent = try store.recentSongs()
            check("sqlite recent", recent.count == 1)

            let artists = try store.artists()
            check("sqlite artists", artists.count == 1 && artists[0].name == "Oasis")

            let artistSongs = try store.songs(forArtistID: artists[0].id)
            check("sqlite artist songs", artistSongs.count == 1)
            check("sqlite artist slug", artists[0].slug == "oasis")

            let songID = try store.songID(forSourceURL: song.sourceURL)
            check("sqlite song id lookup", songID != nil)
            if let songID {
                let prefs = ReaderSongPrefs(
                    songID: songID,
                    transpose: 2,
                    columnCount: 3,
                    fontSize: 18,
                    instrument: .guitar,
                    hideTablature: true,
                    contentMode: .lyricsOnly,
                    scrollMode: .continuous,
                    scrollSpeed: 1.5,
                    metronomeBPM: 110
                )
                try store.upsertPrefs(prefs)
                let loaded = try store.loadPrefs(songID: songID)
                check("sqlite prefs load transpose", loaded?.transpose == 2)
                check("sqlite prefs load content", loaded?.contentMode == .lyricsOnly)
                check("sqlite prefs load scroll", loaded?.scrollMode == .continuous)
            }

            let search = try store.search("wond")
            check("sqlite search song", search.songs.count == 1)
            check("sqlite search song not artist", search.artists.isEmpty)
            let searchArtist = try store.search("oas")
            check("sqlite search artist", searchArtist.artists.count == 1)
            check("sqlite search artist also lists songs", !searchArtist.songs.isEmpty)
            let shortPrefix = try store.search("w")
            check("sqlite search ignores 1-char prefix", shortPrefix.isEmpty)
            let capped = try store.search("so", artistLimit: 2, songLimit: 3)
            check("sqlite search respects song cap", capped.songs.count <= 3)
            check("sqlite search respects artist cap", capped.artists.count <= 2)

            // Artist catalog list + merge
            let catalogFixture = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("MacCifrasTests/Fixtures/oasis-musicas.html")
            let catalogHTML = try String(contentsOf: catalogFixture, encoding: .utf8)
            let catalogEntries = CifraClubParser().parseArtistSongList(
                html: catalogHTML,
                artistSlug: "oasis",
                baseURL: URL(string: "https://www.cifraclub.com.br/oasis/musicas.html")!
            )
            check("catalog parse count", catalogEntries.count >= 3)
            check("catalog parse wonderwall", catalogEntries.contains(where: { $0.title == "Wonderwall" }))
            check(
                "catalog parse anger",
                catalogEntries.contains(where: { $0.title == "Don't Look Back In Anger" })
            )
            check(
                "catalog excludes musicas.html",
                !catalogEntries.contains(where: { $0.sourceURL.absoluteString.contains("musicas") })
            )

            try store.replaceCatalog(artistID: artists[0].id, slug: "oasis", entries: catalogEntries)
            check("catalog sync not needed", !store.needsCatalogSync(artistID: artists[0].id))
            let list = try store.songList(forArtistID: artists[0].id)
            check("catalog list size", list.count == catalogEntries.count)
            check("catalog wonderwall downloaded", list.first(where: { $0.title == "Wonderwall" })?.isDownloaded == true)
            check(
                "catalog anger not downloaded",
                list.first(where: { $0.title == "Don't Look Back In Anger" })?.isDownloaded == false
            )
            let refreshed = try store.artists()
            check("catalog count on artist", refreshed.first?.catalogCount == catalogEntries.count)

            let catalogSearch = try store.search("anger")
            check(
                "search finds catalog-only song",
                catalogSearch.songs.contains(where: { $0.title == "Don't Look Back In Anger" && !$0.isDownloaded })
            )
            let wonderSearch = try store.search("wond")
            check(
                "search prefers downloaded when both exist",
                wonderSearch.songs.contains(where: { $0.title == "Wonderwall" && $0.isDownloaded })
            )
            check(
                "search does not duplicate wonderwall",
                wonderSearch.songs.filter { $0.title == "Wonderwall" }.count == 1
            )
        } catch {
            print("FAIL sqlite \(error)")
            failures += 1
        }

        if failures > 0 {
            fputs("\(failures) failure(s)\n", stderr)
            exit(1)
        }
        print("All smoke tests passed.")
    }
}
