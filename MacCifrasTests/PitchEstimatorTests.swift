import XCTest
@testable import MacCifrasCore

final class PitchEstimatorTests: XCTestCase {
    func testLowEStaysOnTheFundamental() throws {
        let frequency = try XCTUnwrap(estimate(frequency: 82.41))
        XCTAssertEqual(frequency, 82.41, accuracy: 1.5)
    }

    func testConcertAIsStable() throws {
        let frequency = try XCTUnwrap(estimate(frequency: 440))
        XCTAssertEqual(frequency, 440, accuracy: 1.5)
    }

    func testHighEStaysHigh() throws {
        let frequency = try XCTUnwrap(estimate(frequency: 329.63))
        XCTAssertEqual(frequency, 329.63, accuracy: 1.5)
    }

    func testLouderSecondHarmonicDoesNotJumpAnOctave() throws {
        let frequency = try XCTUnwrap(estimate(frequency: 82.41, harmonics: [(2, 1.4)]))
        XCTAssertEqual(frequency, 82.41, accuracy: 3)
    }

    func testLowEWithGuitarHarmonicsStaysLow() throws {
        let frequency = try XCTUnwrap(
            estimate(frequency: 82.41, harmonics: [(2, 4), (3, 2.5), (4, 1.8), (5, 1.2)])
        )
        XCTAssertEqual(frequency, 82.41, accuracy: 3)
    }

    func testShortSliceDoesNotInventAHighNote() {
        XCTAssertNil(estimate(frequency: 82.41, harmonics: [(2, 4), (3, 2.5)], count: 1_024))
    }

    func testOctaveErrorFoldsBackToTheTargetString() {
        let cents = PitchEstimator.centsFoldedToOctave(frequency: 164.81, targetHz: 82.41)
        XCTAssertEqual(cents, 0, accuracy: 5)
    }

    private func estimate(frequency: Double, harmonics: [(Double, Float)] = [], count: Int = 4_096) -> Double? {
        let sampleRate = 48_000.0
        var samples = [Float](repeating: 0, count: count)
        for index in 0..<count {
            let time = Double(index) / sampleRate
            var sample = 0.25 * sin(2 * .pi * frequency * time)
            for (multiple, amplitude) in harmonics {
                sample += Double(amplitude) * 0.25 * sin(2 * .pi * frequency * multiple * time)
            }
            samples[index] = Float(sample)
        }
        return samples.withUnsafeBufferPointer { buffer in
            PitchEstimator.detect(samples: buffer, sampleRate: sampleRate)?.frequency
        }
    }
}
