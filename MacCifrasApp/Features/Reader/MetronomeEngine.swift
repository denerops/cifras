import AppKit
import Foundation

/// Simple BPM clicker. Running state is session-only; BPM lives on AppViewModel prefs.
@MainActor
@Observable
final class MetronomeEngine {
    private(set) var isRunning = false
    private(set) var beatPulse = false

    private var timer: Timer?
    private var bpm: Int = 90

    func setBPM(_ value: Int) {
        bpm = max(40, min(240, value))
        if isRunning {
            restartTimer()
        }
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        restartTimer()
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

    private func restartTimer() {
        timer?.invalidate()
        let interval = 60.0 / Double(bpm)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        timer.tolerance = interval * 0.02
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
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
        if let sound = NSSound(named: NSSound.Name("Tink")) {
            sound.volume = 0.55
            sound.play()
            return
        }
        NSSound.beep()
    }
}
