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

    func testSampleGridStaysOnTempo() {
        let rate = 44_100.0
        XCTAssertEqual(
            MetronomeMeter.sampleTime(origin: 1_000, beatIndex: 0, sampleRate: rate, bpm: 120),
            1_000
        )
        XCTAssertEqual(
            MetronomeMeter.sampleTime(origin: 0, beatIndex: 1, sampleRate: rate, bpm: 120),
            22_050
        )
        XCTAssertEqual(
            MetronomeMeter.sampleTime(origin: 0, beatIndex: 4_000, sampleRate: rate, bpm: 120)
                - MetronomeMeter.sampleTime(origin: 0, beatIndex: 3_999, sampleRate: rate, bpm: 120),
            22_050
        )

        let bpm = 73
        let index = 500
        let expected = Int64((Double(index) * rate * 60.0 / Double(bpm)).rounded())
        XCTAssertEqual(
            MetronomeMeter.sampleTime(origin: 0, beatIndex: index, sampleRate: rate, bpm: bpm),
            expected
        )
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
