import XCTest
@testable import MacCifrasCore

final class TransposeTests: XCTestCase {
    func testSimplifiedChordDropsExtensionsAndSlashBass() {
        XCTAssertEqual(Transpose.simplified("A7(4)"), "A")
        XCTAssertEqual(Transpose.simplified("C#m7"), "C#m")
        XCTAssertEqual(Transpose.simplified("Eb7M"), "Eb")
        XCTAssertEqual(Transpose.simplified("D11/F#"), "D")
        XCTAssertEqual(Transpose.simplified("G/B"), "G")
        XCTAssertEqual(Transpose.simplified("F#dim7"), "F#dim")
        XCTAssertEqual(Transpose.simplified("Am"), "Am")
    }

    func testTransposeMajor() {
        XCTAssertEqual(Transpose.chord("C", by: 1), "C#")
        XCTAssertEqual(Transpose.chord("C", by: 2), "D")
        XCTAssertEqual(Transpose.chord("B", by: 1), "C")
        XCTAssertEqual(Transpose.chord("C", by: -1), "B")
    }

    func testPreservesSuffix() {
        XCTAssertEqual(Transpose.chord("Em7", by: 2), "F#m7")
        XCTAssertEqual(Transpose.chord("A7(4)", by: 2), "B7(4)")
        XCTAssertEqual(Transpose.chord("D4", by: -2), "C4")
        XCTAssertEqual(Transpose.chord("C9", by: 1), "C#9")
    }

    func testFlatPreference() {
        XCTAssertEqual(Transpose.chord("Bb", by: 2), "C")
        XCTAssertEqual(Transpose.chord("Eb", by: -1), "D")
    }

    func testZeroIsIdentity() {
        XCTAssertEqual(Transpose.chord("F#m7", by: 0), "F#m7")
    }

    func testSlashChord() {
        XCTAssertEqual(Transpose.chord("D11/F#", by: 2), "E11/G#")
    }

    func testCapoPlayHintPrefersEasyOpenShapes() {
        let hint = Transpose.capoPlayHint(
            originalKey: "A",
            songCapo: 0,
            transposeSemitones: 0
        )
        XCTAssertEqual(hint, "Toque em A")

        let withCapo = Transpose.capoPlayHint(
            originalKey: "Bb",
            songCapo: 1,
            transposeSemitones: 0
        )
        XCTAssertEqual(withCapo, "Toque em A com capo 1")
    }
}
