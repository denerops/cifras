import XCTest
@testable import MacCifrasCore

final class CifraClubParserTests: XCTestCase {
    func testParseWonderwallFixture() throws {
        let html = try loadFixture("wonderwall")
        let url = URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!
        let song = try CifraClubParser().parse(html: html, sourceURL: url)

        XCTAssertEqual(song.title, "Wonderwall")
        XCTAssertEqual(song.artist, "Oasis")
        XCTAssertEqual(song.key, "Em")
        XCTAssertEqual(song.capo, 2)
        XCTAssertEqual(song.tuning, "E A D G B E")

        let chordNames = song.tokens.compactMap { token -> String? in
            if case .chord(let name) = token.kind { return name }
            return nil
        }
        XCTAssertTrue(chordNames.contains("Em7"))
        XCTAssertTrue(chordNames.contains("A7(4)"))

        let em7 = try XCTUnwrap(song.chord(named: "Em7") ?? song.chords.first { $0.displayName == "Em7" })
        let guitarShape = try XCTUnwrap(em7.preferredShape(for: .guitar))
        XCTAssertEqual(guitarShape.frets.count, 6)
        XCTAssertFalse(guitarShape.frets.allSatisfy { $0.uppercased() == "X" })

        let imageURL = try XCTUnwrap(CifraClubParser().artistImageURL(in: html))
        XCTAssertTrue(imageURL.absoluteString.contains("/letras/"))
        XCTAssertEqual(
            ArtistArtwork.coverURL(from: imageURL).absoluteString,
            "https://akamai.sscdn.co/letras/500x500/fotos/9/7/6/3/9763e45a3226bdaf992a94eab4533913.jpg"
        )
    }

    func testArtistProfileImageURLReadsOgImagePhoto() {
        let html = """
        <meta property="og:image" content="https://akamai.sscdn.co/uploadfile/letras/fotos/3/e/2/4/3e2435c25601df8adbb6cbfe1ab9b73c.jpg"/>
        """
        XCTAssertEqual(
            CifraClubParser().artistProfileImageURL(in: html)?.absoluteString,
            "https://akamai.sscdn.co/uploadfile/letras/fotos/3/e/2/4/3e2435c25601df8adbb6cbfe1ab9b73c.jpg"
        )
    }

    func testArtistProfileImageURLIgnoresNonPhotoOgImage() {
        let html = """
        <meta property="og:image" content="https://akamai.sscdn.co/ccn/_next/static/p/favicon/apple-touch-icon.png"/>
        """
        XCTAssertNil(CifraClubParser().artistProfileImageURL(in: html))
    }

    func testParseWonderwallNextFixture() throws {
        let html = try loadFixture("wonderwall-next")
        let url = URL(string: "https://www.cifraclub.com.br/oasis/wonderwall/")!
        let song = try CifraClubParser().parse(html: html, sourceURL: url)

        XCTAssertEqual(song.title, "Wonderwall")
        XCTAssertEqual(song.artist, "Oasis")
        XCTAssertEqual(song.capo, 2)
        XCTAssertEqual(song.tuning, "E A D G B E")
        XCTAssertEqual(song.id, "1441")

        let chordNames = song.tokens.compactMap { token -> String? in
            if case .chord(let name) = token.kind { return name }
            return nil
        }
        XCTAssertTrue(chordNames.contains("Em7"))
        XCTAssertTrue(chordNames.contains("A7(4)"))

        let tabChords = song.tokens.compactMap { token -> String? in
            if case .tablatureChord(let name) = token.kind { return name }
            return nil
        }
        XCTAssertTrue(tabChords.contains("C9"))

        let a7 = try XCTUnwrap(song.chord(named: "A7(4)"))
        let guitarShape = try XCTUnwrap(a7.preferredShape(for: .guitar))
        XCTAssertEqual(guitarShape.frets, ["X", "0", "2", "0", "3", "0"])
    }

    func testParseIgnoresReactSongDataRefsInTitle() throws {
        // Minimal Next.js flight noise that previously leaked into the title.
        let html = """
        <html><head><title>Corcovado - Tom Jobim - Cifra Club</title></head>
        <body>
        <div id="cifra"><pre>[Intro] <b data-chord-name="Am6">Am6</b>
        </pre></div>
        <script>
        self.__next_f.push([1,"5:[\\"$\\",\\"$L79\\",null,{\\"song\\":\\"$5:props:children:1:props:songData\\"}],[\\"$\\",\\"$L7e\\",null,{\\"song\\":\\"Corcovado\\",\\"artist\\":\\"Tom Jobim\\"}]]"])
        </script>
        <script>window.__song = { chords: [] };</script>
        </body></html>
        """
        let url = URL(string: "https://www.cifraclub.com.br/tom-jobim/corcovado/")!
        let song = try CifraClubParser().parse(html: html, sourceURL: url)
        XCTAssertEqual(song.title, "Corcovado")
        XCTAssertEqual(song.artist, "Tom Jobim")
        XCTAssertFalse(song.title.contains("props:"))
    }

    func testTokenizeDecodesHexHTMLEntitiesInLyrics() {
        let tokens = CifraClubParser().tokenizeCifra(
            "Why&#x27;re you scared? (I&#x27;m not scared)"
        )
        let text = tokens.compactMap { token -> String? in
            if case .text(let value) = token.kind { return value }
            return nil
        }.joined()
        XCTAssertEqual(text, "Why're you scared? (I'm not scared)")
        XCTAssertFalse(text.contains("&#"))
    }

    func testParseKeepsShapesWhenFingersStringSitsInShapesObject() throws {
        let html = """
        <html><head><title>Stop Crying Your Heart Out - Oasis - Cifra Club</title></head>
        <body>
        <article data-chord-container="true"><pre data-chord-content="true">[Intro] <b data-chord-name="Bm">Bm</b>
        Hold up
        </pre></article>
        <script>self.__next_f.push([1,"{\\"chords\\":[{\\"chord\\":\\"Bm\\",\\"alt\\":\\"Bm\\",\\"shapes\\":{\\"guitar\\":[\\"X 2 4 4 3 2\\"],\\"keyboard\\":[\\"12 3 7\\"],\\"ukulele\\":[\\"4 2 2 2\\"],\\"cavaco\\":[\\"4 4 3 4\\"]}},{\\"chord\\":\\"Bm11/A\\",\\"alt\\":\\"Bm11/A\\",\\"shapes\\":{\\"fingers\\":\\"2 3 4\\",\\"guitar\\":[\\"X 0 4 4 3 0\\"],\\"keyboard\\":[],\\"ukulele\\":[],\\"cavaco\\":[]}}]}"])</script>
        </body></html>
        """
        let url = URL(string: "https://www.cifraclub.com.br/oasis/stop-crying-your-heart-out/")!
        let song = try CifraClubParser().parse(html: html, sourceURL: url)

        XCTAssertEqual(song.availableInstruments.sorted(by: { $0.rawValue < $1.rawValue }), [
            .guitar, .keyboard, .ukulele, .cavaquinho,
        ].sorted(by: { $0.rawValue < $1.rawValue }))

        let bm = try XCTUnwrap(song.chord(named: "Bm"))
        XCTAssertEqual(bm.preferredShape(for: .guitar)?.frets, ["X", "2", "4", "4", "3", "2"])

        let slash = try XCTUnwrap(song.chord(named: "Bm11/A"))
        XCTAssertEqual(slash.preferredShape(for: .guitar)?.frets, ["X", "0", "4", "4", "3", "0"])
    }

    func testNormalizeURLStripsFragment() throws {
        let url = try CifraClubClient.normalizeURL(
            from: "https://www.cifraclub.com.br/oasis/wonderwall/#tabs=false&instrument=keyboard"
        )
        XCTAssertEqual(url.absoluteString, "https://www.cifraclub.com.br/oasis/wonderwall/")
        XCTAssertNil(url.fragment)
    }

    func testNormalizeURLRejectsForeignHost() {
        XCTAssertThrowsError(
            try CifraClubClient.normalizeURL(from: "https://example.com/song")
        )
    }

    private func loadFixture(_ name: String) throws -> String {
        #if SWIFT_PACKAGE
        let url = Bundle.module.url(forResource: name, withExtension: "html", subdirectory: nil)
            ?? Bundle.module.url(forResource: name, withExtension: "html", subdirectory: "Fixtures")
        if let url {
            return try String(contentsOf: url, encoding: .utf8)
        }
        #endif

        let bundle = Bundle(for: CifraClubParserTests.self)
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
