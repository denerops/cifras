import AVFoundation
import Foundation
import Observation

/// Plays a chord from bundled Cifra Club instrument samples (strum then full chord).
@MainActor
@Observable
public final class ChordSoundPlayer {
    public static let shared = ChordSoundPlayer()

    public private(set) var isPlaying = false

    private var memory: [String: Data] = [:]
    private var players: [AVAudioPlayer] = []
    private var playGeneration = 0

    private init() {}

    public func play(
        shape: ChordShape,
        instrument: InstrumentKind,
        transposeSemitones: Int = 0,
        capo: Int = 0
    ) async {
        let notes = ChordMIDI.midiNotes(
            shape: shape,
            instrument: instrument,
            transposeSemitones: transposeSemitones,
            capo: capo
        )
        guard !notes.isEmpty else { return }

        playGeneration += 1
        let generation = playGeneration
        stopPlayers()
        isPlaying = true

        let kind = shape.instrument == .unknown ? instrument : shape.instrument
        let bank = ChordMIDI.sampleBank(for: kind)
        let isKeyboard = kind == .keyboard
        let gain: Float = kind == .ukulele ? 1.6 : 1.0

        do {
            try configureAudioSession()
            var samples: [Data] = []
            samples.reserveCapacity(notes.count)
            for midi in notes {
                if let data = sampleData(bank: bank, midi: midi) {
                    samples.append(data)
                }
            }
            guard generation == playGeneration else { return }
            guard !samples.isEmpty else {
                isPlaying = false
                return
            }

            var scheduled: [AVAudioPlayer] = []
            scheduled.reserveCapacity(samples.count * 2)
            for data in samples {
                scheduled.append(try makePlayer(data: data, volume: gain))
                scheduled.append(try makePlayer(data: data, volume: gain))
            }
            players = scheduled

            #if os(iOS)
            var arpeggio: [AVAudioPlayer] = []
            var together: [AVAudioPlayer] = []
            arpeggio.reserveCapacity(samples.count)
            together.reserveCapacity(samples.count)
            for index in 0..<samples.count {
                arpeggio.append(scheduled[index * 2])
                together.append(scheduled[index * 2 + 1])
            }
            await playSequentially(
                arpeggio: arpeggio,
                chord: together,
                isKeyboard: isKeyboard,
                generation: generation
            )
            #else
            if let first = scheduled.first {
                first.play()
                first.pause()
                first.currentTime = 0
            }
            let host = scheduled[0].deviceCurrentTime + 0.08
            let count = samples.count
            for index in 0..<count {
                scheduled[index * 2].play(atTime: host + 0.2 * Double(index))
            }
            let chordStart = host + 0.2 * Double(count) + 0.4
            for index in 0..<count {
                let stagger = isKeyboard ? 0 : 0.05 * Double(index)
                scheduled[index * 2 + 1].play(atTime: chordStart + stagger)
            }
            let tail = isKeyboard ? 0.0 : 0.05 * Double(count)
            try await Task.sleep(for: .seconds(0.2 * Double(count) + 0.4 + tail + 1.6))
            #endif
            if generation == playGeneration {
                stopPlayers()
                isPlaying = false
            }
        } catch {
            if generation == playGeneration {
                stopPlayers()
                isPlaying = false
            }
        }
    }

    public func stop() {
        playGeneration += 1
        stopPlayers()
        isPlaying = false
    }

    private func sampleData(bank: Int, midi: Int) -> Data? {
        let key = "\(bank)-\(midi)"
        if let cached = memory[key] {
            return cached
        }
        guard let data = ChordSampleBundle.data(bank: bank, midi: midi) else {
            return nil
        }
        memory[key] = data
        return data
    }

    private func makePlayer(data: Data, volume: Float) throws -> AVAudioPlayer {
        let player = try AVAudioPlayer(data: data, fileTypeHint: AVFileType.mp3.rawValue)
        player.volume = volume
        player.prepareToPlay()
        return player
    }

    #if os(iOS)
    private func playSequentially(
        arpeggio: [AVAudioPlayer],
        chord: [AVAudioPlayer],
        isKeyboard: Bool,
        generation: Int
    ) async {
        for (index, player) in arpeggio.enumerated() {
            guard generation == playGeneration else { return }
            player.currentTime = 0
            player.play()
            if index < arpeggio.count - 1 {
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        guard generation == playGeneration else { return }
        try? await Task.sleep(for: .milliseconds(400))
        for (index, player) in chord.enumerated() {
            guard generation == playGeneration else { return }
            player.currentTime = 0
            player.play()
            if !isKeyboard, index < chord.count - 1 {
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        guard generation == playGeneration else { return }
        try? await Task.sleep(for: .milliseconds(1_600))
    }
    #endif

    private func stopPlayers() {
        for player in players {
            player.stop()
        }
        players = []
    }

    private func configureAudioSession() throws {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
        #endif
    }
}
