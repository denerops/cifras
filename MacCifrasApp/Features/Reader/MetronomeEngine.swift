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
    /// Several copies so overlapping beats still click (NSSound.play returns false if busy).
    private var clickPool: [NSSound] = []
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
        guard !clickPool.isEmpty else {
            NSSound.beep()
            return
        }

        // Round-robin: a fresh instance can start while the previous click is still ringing.
        for _ in 0..<clickPool.count {
            let sound = clickPool[clickIndex % clickPool.count]
            clickIndex += 1
            sound.currentTime = 0
            if sound.play() {
                return
            }
        }
        NSSound.beep()
    }

    private static func makeClickPool(count: Int = 6) -> [NSSound] {
        var pool: [NSSound] = []
        pool.reserveCapacity(count)

        if let prototype = NSSound(named: NSSound.Name("Tink")) {
            for _ in 0..<count {
                if let copy = prototype.copy() as? NSSound {
                    copy.volume = 0.7
                    pool.append(copy)
                }
            }
        }

        if pool.isEmpty,
           let file = NSSound(contentsOfFile: "/System/Library/Sounds/Tink.aiff", byReference: true) {
            for _ in 0..<count {
                if let copy = file.copy() as? NSSound {
                    copy.volume = 0.7
                    pool.append(copy)
                }
            }
        }

        if pool.isEmpty,
           let poke = NSSound(named: NSSound.Name("Pop")) {
            for _ in 0..<count {
                if let copy = poke.copy() as? NSSound {
                    copy.volume = 0.65
                    pool.append(copy)
                }
            }
        }

        return pool
    }
}
