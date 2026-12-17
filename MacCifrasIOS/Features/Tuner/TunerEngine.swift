import AVFoundation
import Foundation
import MacCifrasCore
import os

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

    /// Cents from a chosen string, folding octave mistakes back onto that string.
    func cents(relativeTo targetHz: Double) -> Double? {
        guard hasSignal, let frequency else { return nil }
        return PitchEstimator.centsFoldedToOctave(frequency: frequency, targetHz: targetHz)
    }

    func isClose(to targetHz: Double) -> Bool {
        guard let cents = cents(relativeTo: targetHz) else { return false }
        return abs(cents) <= PitchConstants.inTuneCents
    }

    func gaugePosition(relativeTo targetHz: Double) -> Double {
        guard let cents = cents(relativeTo: targetHz) else { return 0 }
        return max(-1, min(1, cents / PitchConstants.gaugeCentsSpan))
    }

    /// Audio work stays off the MainActor so AVAudioEngine taps never trip isolation checks.
    private let capture = TunerCapture()
    private var detectionContinuation: AsyncStream<PitchEstimate?>.Continuation?
    private var listenTask: Task<Void, Never>?
    /// Locked equal-tempered MIDI note (integer). Note label snaps to this; never crawls.
    private var lockedMidiNote: Int?
    /// Smoothed cents relative to `lockedMidiNote` only (−50…+50 neighborhood).
    private var smoothedCents: Double?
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
                of: PitchEstimate?.self,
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
        lockedMidiNote = nil
        smoothedCents = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func publish(_ detected: PitchEstimate?) {
        let now = Date()
        guard now.timeIntervalSince(lastPublish) >= PitchConstants.publishInterval else { return }
        lastPublish = now

        guard let detected else {
            amplitude *= 0.65
            if amplitude < 0.01 {
                hasSignal = false
                frequency = nil
                noteName = "—"
                octave = nil
                cents = 0
                lockedMidiNote = nil
                smoothedCents = nil
            }
            return
        }

        amplitude = Double(detected.rms)
        let raw = detected.frequency
        frequency = raw

        let midi = 12 * log2(raw / PitchConstants.referenceA4) + 69
        let nearest = Int(midi.rounded())

        // Lock a pitch class from the raw reading. Never EMA-blend across notes.
        let noteChanged: Bool
        if let locked = lockedMidiNote {
            let centsFromLocked = (midi - Double(locked)) * 100
            if abs(centsFromLocked) >= 50 + PitchConstants.noteHysteresisCents {
                lockedMidiNote = nearest
                noteChanged = true
            } else {
                noteChanged = false
            }
        } else {
            lockedMidiNote = nearest
            noteChanged = true
        }

        guard let locked = lockedMidiNote else { return }

        let targetCents = (midi - Double(locked)) * 100
        let nextCents: Double
        if noteChanged || smoothedCents == nil {
            nextCents = targetCents
        } else {
            let alpha = PitchConstants.centsSmoothAlpha
            nextCents = smoothedCents! * (1 - alpha) + targetCents * alpha
        }
        smoothedCents = nextCents

        let noteIndex = locked.modulo(12)
        noteName = PitchConstants.noteNames[noteIndex]
        octave = locked / 12 - 1
        // Gauge only ever shows neighborhood of the locked note.
        cents = max(-PitchConstants.gaugeCentsSpan, min(PitchConstants.gaugeCentsSpan, nextCents))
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
    /// Drop incoming buffers while analysis is still running — prefer freshness over backlog.
    private let isAnalyzing = OSAllocatedUnfairLock(initialState: false)
    private let analysisQueue = DispatchQueue(
        label: "br.com.maccifras.ios.tuner.analysis",
        qos: .userInteractive
    )

    func start(yieldingTo continuation: AsyncStream<PitchEstimate?>.Continuation) throws {
        stop()
        analysisQueue.sync {}
        isAnalyzing.withLock { $0 = false }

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
        let isAnalyzing = isAnalyzing
        let buffers = TapBuffers()

        // The tap often delivers a few hundred frames. Low E needs ~4k at 48 kHz,
        // so the audio thread only appends and the analysis queue sees a full window.
        input.installTap(onBus: 0, bufferSize: 1_024, format: nil) { buffer, _ in
            guard let channelData = buffer.floatChannelData?[0] else { return }
            let frameCount = Int(buffer.frameLength)
            guard frameCount > 0 else { return }

            let stored = buffers.write.append(channelData, count: frameCount)
            guard stored >= TapBuffers.analysisCount else { return }

            let claimed = isAnalyzing.withLock { busy -> Bool in
                if busy { return false }
                busy = true
                return true
            }
            guard claimed else {
                buffers.write.keepNewest(TapBuffers.analysisCount)
                return
            }

            let full = buffers.handOff()
            analysisQueue.async {
                defer { isAnalyzing.withLock { $0 = false } }
                let detected = full.withSamples { samples in
                    PitchEstimator.detect(
                        samples: samples,
                        sampleRate: sampleRate,
                        minFrequency: minFrequency,
                        maxFrequency: maxFrequency,
                        silenceRMS: silenceRMS
                    )
                }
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
    static let minFrequency: Double = 70
    static let maxFrequency: Double = 1_200
    static let silenceRMS: Float = 0.012
    /// ~60 UI updates/s — enough for a responsive needle without thrashing SwiftUI.
    static let publishInterval: TimeInterval = 1.0 / 60.0
    /// Light smoothing of cents while staying on the same locked note.
    static let centsSmoothAlpha: Double = 0.45
    /// Extra cents past ±50 before switching locked note (avoids boundary flicker).
    static let noteHysteresisCents: Double = 8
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

/// Two fixed buffers. The audio thread fills one while analysis reads the other.
private final class TapBuffers: @unchecked Sendable {
    static let analysisCount = 4_096

    private let slots: [SampleScratch]
    private var writeIndex = 0

    init() {
        slots = [
            SampleScratch(capacity: 8_192),
            SampleScratch(capacity: 8_192),
        ]
    }

    var write: SampleScratch { slots[writeIndex] }

    func handOff() -> SampleScratch {
        let full = slots[writeIndex]
        writeIndex ^= 1
        slots[writeIndex].reset()
        return full
    }
}

/// Fixed buffer so the audio tap never allocates.
private final class SampleScratch: @unchecked Sendable {
    private let pointer: UnsafeMutablePointer<Float>
    private let capacity: Int
    private var count = 0

    init(capacity: Int) {
        self.capacity = capacity
        pointer = .allocate(capacity: capacity)
        pointer.initialize(repeating: 0, count: capacity)
    }

    deinit {
        pointer.deinitialize(count: capacity)
        pointer.deallocate()
    }

    func reset() {
        count = 0
    }

    func append(_ source: UnsafePointer<Float>, count incoming: Int) -> Int {
        guard incoming > 0 else { return count }
        if incoming >= capacity {
            pointer.update(from: source.advanced(by: incoming - capacity), count: capacity)
            count = capacity
            return count
        }
        if count + incoming > capacity {
            keepNewest(capacity - incoming)
        }
        pointer.advanced(by: count).update(from: source, count: incoming)
        count += incoming
        return count
    }

    func keepNewest(_ limit: Int) {
        guard count > limit, limit > 0 else { return }
        let drop = count - limit
        for index in 0..<limit {
            pointer[index] = pointer[index + drop]
        }
        count = limit
    }

    func withSamples<T>(_ body: (UnsafeBufferPointer<Float>) -> T) -> T {
        body(UnsafeBufferPointer(start: pointer, count: count))
    }
}

private extension Int {
    func modulo(_ divisor: Int) -> Int {
        let r = self % divisor
        return r >= 0 ? r : r + divisor
    }
}
