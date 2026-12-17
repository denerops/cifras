import Foundation

public struct PitchEstimate: Sendable, Equatable {
    public var frequency: Double
    public var rms: Float

    public init(frequency: Double, rms: Float) {
        self.frequency = frequency
        self.rms = rms
    }
}

/// Guitar-oriented pitch estimate.
///
/// Uses the McLeod NSDF and keeps the first clear peak, then jumps to the
/// strongest peak when that peak is about twice as far (the real fundamental
/// sitting under a louder harmonic).
public enum PitchEstimator {
    public static let minFrequency: Double = 70
    public static let maxFrequency: Double = 1_200
    public static let silenceRMS: Float = 0.012
    public static let inTuneCents: Double = 8
    public static let gaugeCentsSpan: Double = 50

    public static func detect(
        samples: UnsafeBufferPointer<Float>,
        sampleRate: Double,
        minFrequency: Double = minFrequency,
        maxFrequency: Double = maxFrequency,
        silenceRMS: Float = silenceRMS
    ) -> PitchEstimate? {
        let count = samples.count
        // Two cycles of the lowest note. Shorter slices cannot see a low E and
        // otherwise lock onto the top of the search range.
        let minimumCount = Int((sampleRate / minFrequency) * 2)
        guard count >= max(64, minimumCount), sampleRate > 0 else { return nil }

        var sumSquares: Float = 0
        for sample in samples {
            sumSquares += sample * sample
        }
        let rms = sqrt(sumSquares / Float(count))
        guard rms >= silenceRMS else { return nil }

        // Boxcar downsample keeps the inner search small enough for a debug
        // build on the phone. 8 kHz still covers the guitar range.
        let factor = max(1, Int(sampleRate / 8_000))
        let reducedRate = sampleRate / Double(factor)
        let reducedCount = count / factor
        guard reducedCount > 64 else { return nil }

        var centered = [Float](repeating: 0, count: reducedCount)
        var reducedSum: Float = 0
        for index in 0..<reducedCount {
            var bucket: Float = 0
            let base = index * factor
            for offset in 0..<factor {
                bucket += samples[base + offset]
            }
            bucket /= Float(factor)
            centered[index] = bucket
            reducedSum += bucket
        }
        let mean = reducedSum / Float(reducedCount)
        for index in 0..<reducedCount {
            centered[index] -= mean
        }

        let minLag = max(2, Int((reducedRate / maxFrequency).rounded(.down)))
        let maxLag = min(reducedCount / 2, Int((reducedRate / minFrequency).rounded(.up)))
        guard minLag + 1 < maxLag else { return nil }

        var nsdf = [Float](repeating: 0, count: maxLag + 1)
        var keyLag = minLag
        var keyValue: Float = -1
        for lag in minLag...maxLag {
            let value = nsdfValue(centered, lag: lag)
            nsdf[lag] = value
            if value > keyValue {
                keyValue = value
                keyLag = lag
            }
        }
        guard keyValue >= 0.45 else { return nil }

        let gate = keyValue * 0.90
        var chosen = keyLag
        if maxLag > minLag + 1 {
            for lag in (minLag + 1)..<maxLag {
                let value = nsdf[lag]
                if value >= gate, value >= nsdf[lag - 1], value > nsdf[lag + 1] {
                    chosen = lag
                    break
                }
            }
        }

        // Early peak was a harmonic; the strongest peak is one octave lower.
        if chosen < keyLag {
            let ratio = Double(keyLag) / Double(chosen)
            if ratio > 1.85, ratio < 2.2, nsdf[keyLag] >= nsdf[chosen] {
                chosen = keyLag
            }
        }

        // The search floor is not a note. A short or noisy buffer peaks there.
        guard chosen > minLag + 1 else { return nil }

        let refinedLag = parabolicPeak(nsdf, lag: chosen, minLag: minLag, maxLag: maxLag)
        guard refinedLag > 0 else { return nil }
        let frequency = reducedRate / refinedLag
        guard frequency.isFinite, frequency >= minFrequency, frequency <= maxFrequency else {
            return nil
        }
        return PitchEstimate(frequency: frequency, rms: rms)
    }

    /// Cents from `targetHz`, after folding `frequency` into the nearest octave of the target.
    public static func centsFoldedToOctave(frequency: Double, targetHz: Double) -> Double {
        guard frequency > 0, targetHz > 0 else { return 0 }
        let halfOctave = targetHz * 2.squareRoot()
        var folded = frequency
        while folded > halfOctave {
            folded /= 2
        }
        while folded * 2.squareRoot() < targetHz {
            folded *= 2
        }
        return 1_200 * log2(folded / targetHz)
    }

    private static func nsdfValue(_ samples: [Float], lag: Int) -> Float {
        var correlation: Float = 0
        var energy: Float = 0
        let length = samples.count - lag
        guard length > 0 else { return 0 }
        for index in 0..<length {
            let left = samples[index]
            let right = samples[index + lag]
            correlation += left * right
            energy += left * left + right * right
        }
        guard energy > 0 else { return 0 }
        return 2 * correlation / energy
    }

    private static func parabolicPeak(_ nsdf: [Float], lag: Int, minLag: Int, maxLag: Int) -> Double {
        guard lag > minLag, lag < maxLag else { return Double(lag) }
        let earlier = nsdf[lag - 1]
        let center = nsdf[lag]
        let later = nsdf[lag + 1]
        let denominator = earlier - 2 * center + later
        guard abs(denominator) > 1e-6 else { return Double(lag) }
        let delta = 0.5 * (earlier - later) / denominator
        return Double(lag) + Double(min(0.5, max(-0.5, delta)))
    }
}
