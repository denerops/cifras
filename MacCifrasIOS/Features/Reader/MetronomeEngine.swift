import AVFoundation
import Foundation
import MacCifrasCore

/// BPM clicker with accented downbeats. Running state is session-only; BPM lives on AppViewModel prefs.
@MainActor
@Observable
final class MetronomeEngine {
    private(set) var isRunning = false
    private(set) var beatPulse = false
    /// 0 when stopped; 1...beatsPerMeasure while running.
    private(set) var currentBeat = 0
    private(set) var beatsPerMeasure = MetronomeMeter.defaultBeats

    private var timer: Timer?
    private var bpm: Int = 90
    private var accentPool: [AVAudioPlayer] = []
    private var clickPool: [AVAudioPlayer] = []
    private var accentIndex = 0
    private var clickIndex = 0

    init() {
        accentPool = Self.makePool(accent: true)
        clickPool = Self.makePool(accent: false)
    }

    func setBPM(_ value: Int) {
        bpm = max(40, min(240, value))
        if isRunning {
            restartTimer(fireImmediately: false)
        }
    }

    func setBeatsPerMeasure(_ value: Int) {
        beatsPerMeasure = MetronomeMeter.clamped(value)
        if currentBeat > beatsPerMeasure {
            currentBeat = 1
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
        currentBeat = 0
        restartTimer(fireImmediately: true)
    }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
        beatPulse = false
        currentBeat = 0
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
        currentBeat = MetronomeMeter.nextBeat(after: currentBeat, beatsPerMeasure: beatsPerMeasure)
        playClick(accent: MetronomeMeter.isDownbeat(currentBeat))
        beatPulse = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            beatPulse = false
        }
    }

    private func playClick(accent: Bool) {
        let pool = accent ? accentPool : clickPool
        var index = accent ? accentIndex : clickIndex
        defer {
            if accent {
                accentIndex = index
            } else {
                clickIndex = index
            }
        }

        guard !pool.isEmpty else { return }

        for _ in 0..<pool.count {
            let player = pool[index % pool.count]
            index += 1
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

    private static func makePool(accent: Bool, count: Int = 6) -> [AVAudioPlayer] {
        guard let data = MetronomeClickSound.wav(accent: accent) else { return [] }
        var pool: [AVAudioPlayer] = []
        pool.reserveCapacity(count)
        for _ in 0..<count {
            guard let player = try? AVAudioPlayer(data: data) else { continue }
            player.volume = accent ? 1.0 : 0.75
            player.prepareToPlay()
            pool.append(player)
        }
        return pool
    }
}
