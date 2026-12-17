import MacCifrasCore
import SwiftUI

struct MetronomeView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            VStack(alignment: .leading, spacing: 28) {
                Text("Metrônomo")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)

                Spacer(minLength: 0)

                VStack(spacing: 18) {
                    Text("\(model.metronomeBPM)")
                        .font(.system(size: 92, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity)
                    Text("BPM")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)

                    beatDots
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)

                    HStack(spacing: 16) {
                        meterStepper
                        Spacer(minLength: 8)
                        playButton
                    }

                    bpmSlider

                    Button {
                        model.tapTempo()
                    } label: {
                        Label("Tap tempo", systemImage: "hand.tap")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
                    .accessibilityLabel("Definir BPM tocando no ritmo")
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var beatDots: some View {
        HStack(spacing: 10) {
            ForEach(1...model.metronomeBeatsPerMeasure, id: \.self) { beat in
                let isCurrent = model.metronome.currentBeat == beat
                let isDownbeat = MetronomeMeter.isDownbeat(beat)
                Circle()
                    .fill(isCurrent ? AppTheme.accent : Color.secondary.opacity(isDownbeat ? 0.42 : 0.22))
                    .frame(width: isDownbeat ? 16 : 12, height: isDownbeat ? 16 : 12)
                    .scaleEffect(isCurrent ? 1.2 : 1)
            }
        }
        .animation(.easeOut(duration: 0.08), value: model.metronome.currentBeat)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Batidas do compasso")
    }

    private var meterStepper: some View {
        HStack(spacing: 8) {
            stepButton(systemName: "minus", label: "Menos batidas no compasso") {
                model.setMetronomeBeats(model.metronomeBeatsPerMeasure - 1)
            }
            .disabled(model.metronomeBeatsPerMeasure <= MetronomeMeter.minBeats)

            Text("\(model.metronomeBeatsPerMeasure)/4")
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(minWidth: 52)

            stepButton(systemName: "plus", label: "Mais batidas no compasso") {
                model.setMetronomeBeats(model.metronomeBeatsPerMeasure + 1)
            }
            .disabled(model.metronomeBeatsPerMeasure >= MetronomeMeter.maxBeats)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.metronomeBeatsPerMeasure) batidas por compasso")
    }

    private var playButton: some View {
        Button {
            model.toggleMetronome()
        } label: {
            Image(systemName: model.metronome.isRunning ? "stop.fill" : "play.fill")
                .font(.title2.weight(.bold))
                .foregroundStyle(.black)
                .frame(width: 64, height: 64)
                .background(Circle().fill(AppTheme.accent))
        }
        .buttonStyle(.interactiveIcon)
        .accessibilityLabel(model.metronome.isRunning ? "Parar metrônomo" : "Iniciar metrônomo")
    }

    private var bpmSlider: some View {
        HStack(spacing: 12) {
            stepButton(systemName: "minus", label: "Diminuir BPM") {
                model.setMetronomeBPM(model.metronomeBPM - 1)
            }
            .disabled(model.metronomeBPM <= 40)

            Slider(
                value: Binding(
                    get: { Double(model.metronomeBPM) },
                    set: { model.setMetronomeBPM(Int($0.rounded())) }
                ),
                in: 40...240,
                step: 1
            )
            .tint(AppTheme.accent)
            .accessibilityLabel("BPM")

            stepButton(systemName: "plus", label: "Aumentar BPM") {
                model.setMetronomeBPM(model.metronomeBPM + 1)
            }
            .disabled(model.metronomeBPM >= 240)
        }
    }

    private func stepButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.interactiveIcon)
        .accessibilityLabel(label)
    }
}
