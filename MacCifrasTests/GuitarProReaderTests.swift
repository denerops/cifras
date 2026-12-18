import XCTest
@testable import MacCifrasCore

final class GuitarProReaderTests: XCTestCase {
    func testScaleGP5BecomesWrittenGuitarPitches() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/escala.gp5")
        let partitura = try GuitarProReader.partitura(from: Data(contentsOf: url))
        XCTAssertEqual(partitura.tempo, 90)
        XCTAssertEqual(partitura.parts.count, 1)
        XCTAssertEqual(partitura.parts[0].name, "Violão")
        let measure = partitura.parts[0].staves[0].measures[0]
        XCTAssertEqual(measure.fifths, 0)
        XCTAssertEqual(measure.time, .common)
        XCTAssertEqual(measure.events.count, 3)
        XCTAssertEqual(measure.events[0].pitches, [SpelledPitch(step: .e, octave: 5)])
        XCTAssertEqual(measure.events[0].length, .quarter)
        XCTAssertEqual(measure.events[1].pitches, [SpelledPitch(step: .f, alter: 1, octave: 5)])
        XCTAssertEqual(measure.events[1].length, .eighth)
        XCTAssertEqual(measure.events[2].pitches, [SpelledPitch(step: .g, octave: 5)])
    }

    func testCatalogReadsDownloadCards() {
        let html = """
        <a href="https://www.cifraclub.com.br/ajax/gp_partitura_download.php?c=55676&amp;a=1417&amp;m=3780&amp;t=6&amp;arq=oceano.gpx">
        <p style="--lineClamp:1">Solo</p>
        <a href="https://www.cifraclub.com.br/ajax/gp_partitura_download.php?c=930&amp;a=1417&amp;m=3780&amp;t=6&amp;arq=oceano.gp5">
        <p style="--lineClamp:1">Principal</p>
        """
        let versions = PartituraCatalog.versions(in: html)
        XCTAssertEqual(versions.map(\.name), ["Principal", "Solo"])
        XCTAssertEqual(versions[0].id, 930)
        XCTAssertEqual(versions[0].fileName, "oceano.gp5")
    }

    func testGuitarProPageStripsTheCifraVersion() {
        let url = URL(string: "https://www.cifraclub.com.br/djavan/oceano/simplificada/")!
        XCTAssertEqual(
            PartituraCatalog.pageURL(for: url)?.absoluteString,
            "https://www.cifraclub.com.br/djavan/oceano/guitarpro/"
        )
    }

    func testGuitarPro6IsRejected() {
        let data = Data("BCFZrest".utf8)
        XCTAssertThrowsError(try GuitarProReader.partitura(from: data))
    }

    func testOceanoGP4WhenCached() throws {
        let url = URL(fileURLWithPath: "/tmp/djavan-oceano.gp4")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let partitura = try GuitarProReader.partitura(from: Data(contentsOf: url))
        XCTAssertEqual(partitura.tempo, 130)
        XCTAssertEqual(partitura.parts.count, 4)
        XCTAssertEqual(partitura.parts[0].staves[0].measures.count, 68)
    }

    func testOceanoPrincipalWhenCached() throws {
        let url = URL(fileURLWithPath: "/tmp/djavan-oceano.gp3")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let partitura = try GuitarProReader.partitura(from: Data(contentsOf: url))
        XCTAssertEqual(partitura.tempo, 90)
        XCTAssertEqual(partitura.parts[0].staves[0].measures.count, 76)
        let first = partitura.parts[0].staves[0].measures[0].events[0]
        XCTAssertEqual(first.pitches.map(\.midi).sorted(), [62, 69, 74, 76])
    }
}
