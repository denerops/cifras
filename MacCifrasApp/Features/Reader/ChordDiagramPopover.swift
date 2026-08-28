import MacCifrasCore
import SwiftUI

/// Chord diagram plus Cifra Club-style prev/next voicing controls.
struct ChordDiagramPopoverContent: View {
    let displayName: String
    let chord: Chord?
    let instrument: InstrumentKind
    var transposeSemitones: Int = 0
    var capo: Int = 0

    @Environment(ChordShapeSelection.self) private var selection
    @State private var isPlaying = false

    private var instrumentShapes: [ChordShape] {
        chord?.shapes(for: instrument) ?? []
    }

    private var selectedIndex: Int {
        guard let chord else { return 0 }
        return selection.index(shapeName: chord.shapeName, instrument: instrument)
    }

    private var selectedShape: ChordShape? {
        chord?.shape(for: instrument, index: selectedIndex)
    }

    private var canPlay: Bool {
        guard let selectedShape else { return false }
        return !ChordMIDI.midiNotes(
            shape: selectedShape,
            instrument: instrument,
            transposeSemitones: transposeSemitones,
            capo: capo
        ).isEmpty
    }

    var body: some View {
        Group {
            if let selectedShape {
                VStack(spacing: 2) {
                    HStack(alignment: .center, spacing: 2) {
                        if instrumentShapes.count > 1 {
                            cycleButton(delta: -1, systemImage: "chevron.left", label: "Posição anterior")
                        }
                        FretboardView(shape: selectedShape, title: displayName)
                        if instrumentShapes.count > 1 {
                            cycleButton(delta: 1, systemImage: "chevron.right", label: "Próxima posição")
                        }
                    }
                    if canPlay {
                        playButton
                    }
                    if instrumentShapes.count > 1 {
                        Text("\(selectedIndex + 1) / \(instrumentShapes.count)")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 8)
                            .accessibilityLabel("Posição \(selectedIndex + 1) de \(instrumentShapes.count)")
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(displayName)
                        .font(.headline)
                    Text("Sem diagrama para este instrumento.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
            }
        }
    }

    private var playButton: some View {
        Button {
            playChordSound()
        } label: {
            Image(systemName: isPlaying ? "speaker.wave.2.fill" : "speaker.wave.2")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isPlaying ? AppTheme.accent : .secondary)
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPlaying)
        .accessibilityLabel("Tocar acorde")
    }

    private func playChordSound() {
        guard let selectedShape, !isPlaying else { return }
        isPlaying = true
        Task {
            await ChordSoundPlayer.shared.play(
                shape: selectedShape,
                instrument: instrument,
                transposeSemitones: transposeSemitones,
                capo: capo
            )
            isPlaying = false
        }
    }

    private func cycleButton(delta: Int, systemImage: String, label: String) -> some View {
        Button {
            guard let chord else { return }
            selection.cycle(
                shapeName: chord.shapeName,
                instrument: instrument,
                count: instrumentShapes.count,
                delta: delta
            )
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
