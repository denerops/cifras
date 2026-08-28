import XCTest
@testable import MacCifrasCore

final class ChordMIDITests: XCTestCase {
    func testGuitarCMajorShape() {
        let shape = ChordShape(
            instrumentType: InstrumentKind.guitar.rawValue,
            tuning: "default",
            frets: ["X", "3", "2", "0", "1", "0"]
        )
        XCTAssertEqual(
            ChordMIDI.midiNotes(shape: shape, instrument: .guitar),
            [48, 52, 55, 60, 64]
        )
    }

    func testGuitarOpenEMinor() {
        let shape = ChordShape(
            instrumentType: InstrumentKind.guitar.rawValue,
            tuning: "default",
            frets: ["0", "2", "2", "0", "0", "0"]
        )
        XCTAssertEqual(
            ChordMIDI.midiNotes(shape: shape, instrument: .guitar),
            [40, 47, 52, 55, 59, 64]
        )
    }

    func testUkuleleCMajor() {
        let shape = ChordShape(
            instrumentType: InstrumentKind.ukulele.rawValue,
            tuning: "default",
            frets: ["0", "0", "0", "3"]
        )
        XCTAssertEqual(
            ChordMIDI.midiNotes(shape: shape, instrument: .ukulele),
            [55, 60, 64, 72]
        )
    }

    func testCavacoCMajor() {
        let shape = ChordShape(
            instrumentType: InstrumentKind.cavaquinho.rawValue,
            tuning: "default",
            frets: ["2", "0", "1", "2"]
        )
        XCTAssertEqual(
            ChordMIDI.midiNotes(shape: shape, instrument: .cavaquinho),
            [64, 67, 72, 76]
        )
    }

    func testKeyboardCMajor() {
        let shape = ChordShape(
            instrumentType: InstrumentKind.keyboard.rawValue,
            tuning: "default",
            frets: ["1", "5", "8"]
        )
        XCTAssertEqual(
            ChordMIDI.midiNotes(shape: shape, instrument: .keyboard),
            [48, 52, 55]
        )
    }

    func testTransposeAndCapoShiftPitch() {
        let shape = ChordShape(
            instrumentType: InstrumentKind.guitar.rawValue,
            tuning: "default",
            frets: ["0", "2", "2", "0", "0", "0"]
        )
        XCTAssertEqual(
            ChordMIDI.midiNotes(shape: shape, instrument: .guitar, transposeSemitones: 2),
            [42, 49, 54, 57, 61, 66]
        )
        XCTAssertEqual(
            ChordMIDI.midiNotes(shape: shape, instrument: .guitar, capo: 2),
            [42, 49, 54, 57, 61, 66]
        )
    }

    func testSampleBanksMatchCifraClub() {
        XCTAssertEqual(ChordMIDI.sampleBank(for: .keyboard), 0)
        XCTAssertEqual(ChordMIDI.sampleBank(for: .guitar), 1)
        XCTAssertEqual(ChordMIDI.sampleBank(for: .cavaquinho), 1)
        XCTAssertEqual(ChordMIDI.sampleBank(for: .ukulele), 3)
    }
}
