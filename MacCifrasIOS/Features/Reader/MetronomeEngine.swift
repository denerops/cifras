import AVFoundation
import Foundation
import MacCifrasCore

/// BPM clicker with accented downbeats. Clicks are scheduled on the audio clock.
@MainActor
@Observable
final class MetronomeEngine {
    private(set) var isRunning = false
    private(set) var beatPulse = false
    /// 0 when stopped; 1...beatsPerMeasure while running.
    private(set) var currentBeat = 0
    private(set) var beatsPerMeasure = MetronomeMeter.defaultBeats

    private var bpm: Int = 90
    private var pulseGeneration = 0
    private let clock = MetronomeClock()

    init() {
        clock.onBeat = { [weak self] beat in
            Task { @MainActor in
                self?.showBeat(beat)
            }
        }
    }

    func setBPM(_ value: Int) {
        bpm = max(40, min(240, value))
        clock.setBPM(bpm)
    }

    func setBeatsPerMeasure(_ value: Int) {
        beatsPerMeasure = MetronomeMeter.clamped(value)
        clock.setBeatsPerMeasure(beatsPerMeasure)
        if currentBeat > beatsPerMeasure {
            currentBeat = 1
        }
    }

    func start() {
        guard !isRunning else { return }
        try? Self.configureAudioSession()
        currentBeat = 0
        guard clock.start(bpm: bpm, beatsPerMeasure: beatsPerMeasure) else { return }
        isRunning = true
    }

    func stop() {
        isRunning = false
        clock.stop()
        beatPulse = false
        currentBeat = 0
        pulseGeneration += 1
    }

    func toggle() {
        if isRunning {
            stop()
        } else {
            start()
        }
    }

    private func showBeat(_ beat: Int) {
        guard isRunning else { return }
        currentBeat = beat
        beatPulse = true
        pulseGeneration += 1
        let generation = pulseGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(70))
            guard generation == pulseGeneration else { return }
            beatPulse = false
        }
    }

    private static func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
    }
}
