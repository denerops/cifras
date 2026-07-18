import XCTest
@testable import MacCifrasCore

final class ChordPresentationTests: XCTestCase {
    func testResolveTransposesDisplayNameAndKeepsOriginalLookup() {
        let chord = Chord(
            displayName: "C",
            shapeName: "C",
            shapes: []
        )
        let song = SongDocument(
            id: "1",
            title: "T",
            artist: "A",
            key: "C",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/a/t/")!,
            tokens: [],
            chords: [chord]
        )

        let model = ChordPresentation.resolve(
            bodyName: "C",
            transposeSemitones: 2,
            song: song,
            instrument: .guitar
        )

        XCTAssertEqual(model.displayName, "D")
        XCTAssertEqual(model.chord?.displayName, "C")
        XCTAssertEqual(model.instrument, .guitar)
    }
}
