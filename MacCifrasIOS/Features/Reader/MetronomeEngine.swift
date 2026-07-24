import AVFoundation
import Foundation

/// Simple BPM clicker. Running state is session-only; BPM lives on AppViewModel prefs.
@MainActor
@Observable
final class MetronomeEngine {
    private(set) var isRunning = false
    private(set) var beatPulse = false

    private var timer: Timer?
    private var bpm: Int = 90
    /// Several players so overlapping beats still click while a previous sample rings.
    private var clickPool: [AVAudioPlayer] = []
    private var clickIndex = 0

    init() {
        clickPool = Self.makeClickPool()
    }

    func setBPM(_ value: Int) {
        bpm = max(40, min(240, value))
        if isRunning {
            restartTimer(fireImmediately: false)
        }
    }

    func start() {
        guard !isRunning else { return }
        do {
            try Self.configureAudioSession()
        } catch {
            // Still try to run — session may already be active from another feature.
        }
        isRunning = true
        restartTimer(fireImmediately: true)
    }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
        beatPulse = false
    }

    func toggle() {
        if isRunning {
            stop()
        } else {
            start()
        }
    }

    private func restartTimer(fireImmediately: Bool) {
        timer?.invalidate()
        let interval = 60.0 / Double(bpm)
        // Fire on the main run loop directly — avoid Task hops that can drop/coalesce beats.
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated {
                self.tick()
            }
        }
        timer.tolerance = min(0.012, interval * 0.03)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        if fireImmediately {
            tick()
        }
    }

    private func tick() {
        playClick()
        beatPulse = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            beatPulse = false
        }
    }

    private func playClick() {
        guard !clickPool.isEmpty else { return }

        for _ in 0..<clickPool.count {
            let player = clickPool[clickIndex % clickPool.count]
            clickIndex += 1
            player.currentTime = 0
            if player.play() {
                return
            }
        }
    }

    private static func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
    }

    private static func makeClickPool(count: Int = 6) -> [AVAudioPlayer] {
        guard let data = makeClickWAV() else { return [] }
        var pool: [AVAudioPlayer] = []
        pool.reserveCapacity(count)
        for _ in 0..<count {
            guard let player = try? AVAudioPlayer(data: data) else { continue }
            player.volume = 0.85
            player.prepareToPlay()
            pool.append(player)
        }
        return pool
    }

    /// Short decaying sine tick as an in-memory WAV (no bundled asset needed).
    private static func makeClickWAV() -> Data? {
        let sampleRate = 44_100
        let duration = 0.045
        let frequency = 1_250.0
        let sampleCount = Int(Double(sampleRate) * duration)
        guard sampleCount > 0 else { return nil }

        var samples = [Int16](repeating: 0, count: sampleCount)
        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleRate)
            let envelope = exp(-t * 55)
            let value = sin(2 * Double.pi * frequency * t) * envelope
            samples[i] = Int16(max(-1, min(1, value)) * Double(Int16.max) * 0.7)
        }

        let dataSize = sampleCount * MemoryLayout<Int16>.size
        var data = Data()
        data.reserveCapacity(44 + dataSize)

        func appendASCII(_ string: String) {
            data.append(contentsOf: string.utf8)
        }
        func appendUInt16(_ value: UInt16) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        func appendUInt32(_ value: UInt32) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendUInt32(UInt32(36 + dataSize))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32(16) // PCM chunk size
        appendUInt16(1) // audio format = PCM
        appendUInt16(1) // mono
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(sampleRate * MemoryLayout<Int16>.size)) // byte rate
        appendUInt16(UInt16(MemoryLayout<Int16>.size)) // block align
        appendUInt16(16) // bits per sample
        appendASCII("data")
        appendUInt32(UInt32(dataSize))
        for sample in samples {
            var little = sample.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        return data
    }
}
