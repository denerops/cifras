import XCTest
@testable import MacCifrasCore

final class TransposeTests: XCTestCase {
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
}
