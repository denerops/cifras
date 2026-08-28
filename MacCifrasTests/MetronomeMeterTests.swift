import XCTest
@testable import MacCifrasCore

final class MetronomeMeterTests: XCTestCase {
    func testNextBeatWrapsAndTreatsStoppedAsDownbeat() {
        XCTAssertEqual(MetronomeMeter.nextBeat(after: 0, beatsPerMeasure: 4), 1)
        XCTAssertEqual(MetronomeMeter.nextBeat(after: 1, beatsPerMeasure: 4), 2)
        XCTAssertEqual(MetronomeMeter.nextBeat(after: 3, beatsPerMeasure: 4), 4)
        XCTAssertEqual(MetronomeMeter.nextBeat(after: 4, beatsPerMeasure: 4), 1)
        XCTAssertEqual(MetronomeMeter.nextBeat(after: 3, beatsPerMeasure: 3), 1)
        XCTAssertEqual(MetronomeMeter.nextBeat(after: 1, beatsPerMeasure: 1), 1)
    }

    func testClampedBeatsStayInRange() {
        XCTAssertEqual(MetronomeMeter.clamped(0), MetronomeMeter.minBeats)
        XCTAssertEqual(MetronomeMeter.clamped(99), MetronomeMeter.maxBeats)
        XCTAssertEqual(MetronomeMeter.clamped(4), 4)
        XCTAssertTrue(MetronomeMeter.isDownbeat(1))
        XCTAssertFalse(MetronomeMeter.isDownbeat(2))
    }

    func testClickWAVIsRIFFAndAccentDiffersFromRegular() {
        guard let accent = MetronomeClickSound.wav(accent: true),
              let click = MetronomeClickSound.wav(accent: false)
        else {
            return XCTFail("WAV generation failed")
        }
        XCTAssertEqual(String(data: accent.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: click.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertGreaterThan(accent.count, 44)
        XCTAssertNotEqual(accent, click)
    }
}
