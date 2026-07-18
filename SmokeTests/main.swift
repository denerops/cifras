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

            let search = try store.search("wond")
            check("sqlite search song", search.songs.count == 1)
            check("sqlite search song not artist", search.artists.isEmpty)
            let searchArtist = try store.search("oas")
            check("sqlite search artist", searchArtist.artists.count == 1)
            check("sqlite search artist also lists songs", !searchArtist.songs.isEmpty)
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
