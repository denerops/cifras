import AVFoundation
import Foundation
import os

/// Sample-accurate click scheduler.
///
/// Beats are placed on the audio player's timeline, ahead of when they sound.
/// A timer only refills that queue. It does not decide when a click is heard.
public final class MetronomeClock: @unchecked Sendable {
    public var onBeat: (@Sendable (Int) -> Void)? {
        get { beatHandler.withLock { $0 } }
        set { beatHandler.withLock { $0 = newValue } }
    }

    private let beatHandler = OSAllocatedUnfairLock<(@Sendable (Int) -> Void)?>(initialState: nil)
    private let generationBox = OSAllocatedUnfairLock(initialState: 0)

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let queue = DispatchQueue(label: "br.com.maccifras.metronome", qos: .userInteractive)
    private let format: AVAudioFormat?
    private var accentBuffers: [AVAudioPCMBuffer] = []
    private var clickBuffers: [AVAudioPCMBuffer] = []
    private var accentCursor = 0
    private var clickCursor = 0
    private var attached = false
    private var refill: DispatchSourceTimer?

    private var running = false
    private var bpm = 90
    private var beatsPerMeasure = MetronomeMeter.defaultBeats
    private var gridOrigin: Int64 = 0
    private var nextIndex = 0
    private var nextBeat = 1

    private static let sampleRate: Double = 44_100

    public init() {
        format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1)
    }

    public func start(bpm: Int, beatsPerMeasure: Int) -> Bool {
        queue.sync {
            self.bpm = Self.clampedBPM(bpm)
            self.beatsPerMeasure = MetronomeMeter.clamped(beatsPerMeasure)
            do {
                try startLocked()
                return running
            } catch {
                stopLocked()
                return false
            }
        }
    }

    public func stop() {
        queue.sync {
            stopLocked()
        }
    }

    public func setBPM(_ bpm: Int) {
        let clamped = Self.clampedBPM(bpm)
        queue.async { [weak self] in
            self?.applyBPM(clamped)
        }
    }

    public func setBeatsPerMeasure(_ beats: Int) {
        let clamped = MetronomeMeter.clamped(beats)
        queue.async { [weak self] in
            guard let self else { return }
            self.beatsPerMeasure = clamped
            if self.nextBeat > clamped {
                self.nextBeat = 1
            }
        }
    }

    private func startLocked() throws {
        guard !running else { return }
        prepareGraph()
        guard !accentBuffers.isEmpty, !clickBuffers.isEmpty else { return }
        engine.isAutoShutdownEnabled = false
        if !engine.isRunning {
            try engine.start()
        }
        if !player.isPlaying {
            player.play()
        }
        generationBox.withLock { $0 += 1 }
        running = true
        gridOrigin = 0
        nextIndex = 0
        nextBeat = 1
        startRefill()
    }

    private func stopLocked() {
        generationBox.withLock { $0 += 1 }
        running = false
        stopRefill()
        player.stop()
        engine.stop()
        gridOrigin = 0
        nextIndex = 0
        nextBeat = 1
    }

    /// The click already queued keeps its time. Later clicks use the new tempo.
    private func applyBPM(_ bpm: Int) {
        guard bpm != self.bpm else { return }
        if running, nextIndex > 0 {
            let lastSample = MetronomeMeter.sampleTime(
                origin: gridOrigin,
                beatIndex: nextIndex - 1,
                sampleRate: Self.sampleRate,
                bpm: self.bpm
            )
            gridOrigin = lastSample
            nextIndex = 1
        }
        self.bpm = bpm
    }

    private func prepareGraph() {
        guard let format else { return }
        if !attached {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            attached = true
        }
        if accentBuffers.isEmpty {
            accentBuffers = (0..<8).compactMap { _ in makeBuffer(accent: true) }
            clickBuffers = (0..<8).compactMap { _ in makeBuffer(accent: false) }
        }
    }

    private func startRefill() {
        stopRefill()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(25), leeway: .milliseconds(5))
        timer.setEventHandler { [weak self] in
            self?.ensureScheduled()
        }
        timer.resume()
        refill = timer
    }

    private func stopRefill() {
        refill?.setEventHandler {}
        refill?.cancel()
        refill = nil
    }

    private func ensureScheduled() {
        guard running, let now = playerSampleTime() else { return }
        let rate = Self.sampleRate
        let interval = rate * 60.0 / Double(bpm)
        let safety = Int64(rate * 0.02)

        if nextIndex == 0 && gridOrigin == 0 {
            gridOrigin = now + Int64(rate * 0.05)
        }

        var index = nextIndex
        var beat = nextBeat
        var sample = MetronomeMeter.sampleTime(
            origin: gridOrigin,
            beatIndex: index,
            sampleRate: rate,
            bpm: bpm
        )
        while sample < now + safety {
            index += 1
            beat = MetronomeMeter.nextBeat(after: beat, beatsPerMeasure: beatsPerMeasure)
            sample = MetronomeMeter.sampleTime(
                origin: gridOrigin,
                beatIndex: index,
                sampleRate: rate,
                bpm: bpm
            )
        }

        let horizon = now + Int64(max(interval, rate * 0.1))
        var queued: [(AVAudioPCMBuffer, Int64, Int)] = []
        while sample <= horizon && queued.count < 2 {
            queued.append((nextBuffer(accent: MetronomeMeter.isDownbeat(beat)), sample, beat))
            index += 1
            beat = MetronomeMeter.nextBeat(after: beat, beatsPerMeasure: beatsPerMeasure)
            sample = MetronomeMeter.sampleTime(
                origin: gridOrigin,
                beatIndex: index,
                sampleRate: rate,
                bpm: bpm
            )
        }
        guard !queued.isEmpty else { return }
        nextIndex = index
        nextBeat = beat

        let scheduledGeneration = generationBox.withLock { $0 }
        for item in queued {
            let playedBeat = item.2
            let when = AVAudioTime(sampleTime: AVAudioFramePosition(item.1), atRate: rate)
            player.scheduleBuffer(
                item.0,
                at: when,
                options: [],
                completionCallbackType: .dataRendered
            ) { [weak self] _ in
                guard let self else { return }
                let current = self.generationBox.withLock { $0 }
                guard current == scheduledGeneration else { return }
                let handler = self.beatHandler.withLock { $0 }
                DispatchQueue.main.async {
                    handler?(playedBeat)
                }
            }
        }
    }

    private func playerSampleTime() -> Int64? {
        guard let nodeTime = player.lastRenderTime, nodeTime.isSampleTimeValid,
              let playerTime = player.playerTime(forNodeTime: nodeTime),
              playerTime.isSampleTimeValid
        else { return nil }
        return playerTime.sampleTime
    }

    private func nextBuffer(accent: Bool) -> AVAudioPCMBuffer {
        if accent {
            let buffer = accentBuffers[accentCursor % accentBuffers.count]
            accentCursor += 1
            return buffer
        }
        let buffer = clickBuffers[clickCursor % clickBuffers.count]
        clickCursor += 1
        return buffer
    }

    private func makeBuffer(accent: Bool) -> AVAudioPCMBuffer? {
        let duration = accent ? 0.055 : 0.038
        let frequency = accent ? 1_760.0 : 980.0
        let decay = accent ? 42.0 : 62.0
        let amplitude: Float = accent ? 0.84 : 0.52
        let frameCount = AVAudioFrameCount(Self.sampleRate * duration)
        guard let format,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData
        else { return nil }
        buffer.frameLength = frameCount
        let channel = samples[0]
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / Self.sampleRate
            let envelope = exp(-time * decay)
            channel[frame] = Float(sin(2 * Double.pi * frequency * time) * envelope) * amplitude
        }
        return buffer
    }

    private static func clampedBPM(_ bpm: Int) -> Int {
        min(240, max(40, bpm))
    }
}
