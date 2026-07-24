import AVFoundation
import Foundation

/// Live mic pitch detector for the instrument tuner sheet.
@MainActor
@Observable
final class TunerEngine {
    private(set) var isRunning = false
    private(set) var frequency: Double?
    private(set) var noteName: String = "—"
    private(set) var octave: Int?
    /// Deviation from nearest equal-tempered pitch (−50…+50).
    private(set) var cents: Double = 0
    private(set) var amplitude: Double = 0
    private(set) var hasSignal = false
    private(set) var permissionDenied = false
    private(set) var errorMessage: String?

    var isInTune: Bool {
        hasSignal && abs(cents) <= PitchConstants.inTuneCents
    }

    /// −1 (flat) … 0 (in tune) … +1 (sharp), clamped for the gauge.
    var gaugePosition: Double {
        guard hasSignal else { return 0 }
        return max(-1, min(1, cents / PitchConstants.gaugeCentsSpan))
    }

    /// Audio work stays off the MainActor so AVAudioEngine taps never trip isolation checks.
    private let capture = TunerCapture()
    private var detectionContinuation: AsyncStream<PitchDetector.Result?>.Continuation?
    private var listenTask: Task<Void, Never>?
    private var smoothedFrequency: Double?
    private var lastPublish = Date.distantPast

    func start() {
        guard !isRunning else { return }
        errorMessage = nil
        permissionDenied = false

        listenTask?.cancel()
        listenTask = Task { @MainActor in
            let granted = await Self.requestMicrophoneAccess()
            guard !Task.isCancelled else { return }
            guard granted else {
                permissionDenied = true
                errorMessage = "Permita o microfone em Ajustes para usar o afinador."
                return
            }

            do {
                try Self.configureAudioSession()
            } catch {
                errorMessage = error.localizedDescription
                return
            }

            let (stream, continuation) = AsyncStream.makeStream(
                of: PitchDetector.Result?.self,
                bufferingPolicy: .bufferingNewest(1)
            )
            detectionContinuation = continuation

            do {
                // Pass the Sendable continuation itself — never a MainActor-isolated closure.
                try capture.start(yieldingTo: continuation)
            } catch {
                detectionContinuation = nil
                continuation.finish()
                errorMessage = error.localizedDescription
                return
            }

            isRunning = true
            for await detected in stream {
                guard !Task.isCancelled else { break }
                publish(detected)
            }
        }
    }

    func stop() {
        isRunning = false
        listenTask?.cancel()
        listenTask = nil
        detectionContinuation?.finish()
        detectionContinuation = nil
        capture.stop()
        frequency = nil
        noteName = "—"
        octave = nil
        cents = 0
        amplitude = 0
        hasSignal = false
        smoothedFrequency = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func publish(_ detected: PitchDetector.Result?) {
        let now = Date()
        guard now.timeIntervalSince(lastPublish) >= 0.04 else { return }
        lastPublish = now

        guard let detected else {
            amplitude *= 0.85
            if amplitude < 0.01 {
                hasSignal = false
                frequency = nil
                noteName = "—"
                octave = nil
                cents = 0
                smoothedFrequency = nil
            }
            return
        }

        amplitude = Double(detected.rms)
        let alpha = 0.28
        let next: Double
        if let previous = smoothedFrequency {
            next = previous * (1 - alpha) + detected.frequency * alpha
        } else {
            next = detected.frequency
        }
        smoothedFrequency = next
        frequency = next

        let midi = 12 * log2(next / PitchConstants.referenceA4) + 69
        let nearest = midi.rounded()
        let noteIndex = Int(nearest).modulo(12)
        let octaveValue = Int(nearest) / 12 - 1
        noteName = PitchConstants.noteNames[noteIndex]
        octave = octaveValue
        cents = (midi - nearest) * 100
        hasSignal = true
    }

    private static func requestMicrophoneAccess() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    private static func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
        try session.setActive(true)
    }
}

// MARK: - Audio capture (nonisolated)

/// Owns AVAudioEngine. Must not be MainActor-isolated — tap callbacks run on an audio realtime queue.
private final class TunerCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var hasTap = false
    private let analysisQueue = DispatchQueue(
        label: "br.com.maccifras.ios.tuner.analysis",
        qos: .userInteractive
    )

    func start(yieldingTo continuation: AsyncStream<PitchDetector.Result?>.Continuation) throws {
        stop()

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw TunerError.noInput
        }

        let sampleRate = format.sampleRate
        let minFrequency = PitchConstants.minFrequency
        let maxFrequency = PitchConstants.maxFrequency
        let silenceRMS = PitchConstants.silenceRMS
        let analysisQueue = analysisQueue

        // This method is nonisolated, so the tap closure is not MainActor-isolated.
        input.installTap(onBus: 0, bufferSize: 2_048, format: nil) { buffer, _ in
            guard let channelData = buffer.floatChannelData?[0] else { return }
            let frameCount = Int(buffer.frameLength)
            guard frameCount > 32 else { return }

            let samples = Array(UnsafeBufferPointer(start: channelData, count: frameCount))
            analysisQueue.async {
                let detected = PitchDetector.detect(
                    samples: samples,
                    sampleRate: sampleRate,
                    minFrequency: minFrequency,
                    maxFrequency: maxFrequency,
                    silenceRMS: silenceRMS
                )
                continuation.yield(detected)
            }
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }

        lock.lock()
        self.engine = engine
        self.hasTap = true
        lock.unlock()
    }

    func stop() {
        lock.lock()
        let engine = self.engine
        let hasTap = self.hasTap
        self.engine = nil
        self.hasTap = false
        lock.unlock()

        guard let engine else { return }
        if hasTap {
            engine.inputNode.removeTap(onBus: 0)
        }
        engine.stop()
    }
}

// MARK: - Pitch math

private enum PitchConstants: Sendable {
    static let referenceA4: Double = 440
    static let inTuneCents: Double = 8
    static let gaugeCentsSpan: Double = 50
    static let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static let minFrequency: Double = 60
    static let maxFrequency: Double = 1_200
    static let silenceRMS: Float = 0.012
}

private enum TunerError: LocalizedError {
    case noInput

    var errorDescription: String? {
        switch self {
        case .noInput:
            return "Nenhum microfone disponível."
        }
    }
}

private enum PitchDetector: Sendable {
    struct Result: Sendable {
        var frequency: Double
        var rms: Float
    }

    nonisolated static func detect(
        samples: [Float],
        sampleRate: Double,
        minFrequency: Double,
        maxFrequency: Double,
        silenceRMS: Float
    ) -> Result? {
        let count = samples.count
        guard count > 32 else { return nil }

        var sumSquares: Float = 0
        for sample in samples {
            sumSquares += sample * sample
        }
        let rms = sqrt(sumSquares / Float(count))
        guard rms >= silenceRMS else { return nil }

        let minLag = max(2, Int((sampleRate / maxFrequency).rounded(.down)))
        let maxLag = min(count - 1, Int((sampleRate / minFrequency).rounded(.up)))
        guard minLag < maxLag else { return nil }

        var bestLag = minLag
        var bestCorr: Float = -1
        for lag in minLag...maxLag {
            var corr: Float = 0
            var energy1: Float = 0
            var energy2: Float = 0
            let n = count - lag
            for i in 0..<n {
                let a = samples[i]
                let b = samples[i + lag]
                corr += a * b
                energy1 += a * a
                energy2 += b * b
            }
            let denom = sqrt(energy1 * energy2)
            guard denom > 0 else { continue }
            let normalized = corr / denom
            if normalized > bestCorr {
                bestCorr = normalized
                bestLag = lag
            }
        }

        guard bestCorr > 0.55 else { return nil }

        let lag = bestLag
        let y1 = correlation(samples, lag: max(minLag, lag - 1))
        let y2 = correlation(samples, lag: lag)
        let y3 = correlation(samples, lag: min(maxLag, lag + 1))
        let denom = 2 * (2 * y2 - y1 - y3)
        let delta = abs(denom) > 1e-6 ? (y1 - y3) / denom : 0
        let refinedLag = Double(lag) + Double(delta)
        guard refinedLag > 0 else { return nil }

        let frequency = sampleRate / refinedLag
        guard frequency.isFinite, frequency >= minFrequency, frequency <= maxFrequency else {
            return nil
        }
        return Result(frequency: frequency, rms: rms)
    }

    nonisolated private static func correlation(_ samples: [Float], lag: Int) -> Float {
        var corr: Float = 0
        let n = samples.count - lag
        for i in 0..<n {
            corr += samples[i] * samples[i + lag]
        }
        return corr
    }
}

private extension Int {
    func modulo(_ divisor: Int) -> Int {
        let r = self % divisor
        return r >= 0 ? r : r + divisor
    }
}
