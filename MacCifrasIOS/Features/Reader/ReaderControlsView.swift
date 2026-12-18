import MacCifrasCore
import SwiftUI

struct ReaderControlsView: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Ensaio") {
                    HStack {
                        Button {
                            model.transpose(-1)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        VStack(spacing: 2) {
                            Text(model.displayedKey.isEmpty ? "—" : model.displayedKey)
                                .font(.title2.weight(.semibold).monospaced())
                            Text(transposeCaption)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            model.transpose(1)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                    }

                    Button("Tom original") {
                        model.resetTranspose()
                    }
                    .disabled(model.transposeSemitones == 0)

                    if let hint = model.capoPlayHint {
                        Text(hint)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    if model.instrumentsForPicker.count > 1 || model.partituraSession.hasVersions {
                        HStack(spacing: 8) {
                            ForEach(model.instrumentsForPicker, id: \.self) { instrument in
                                let selected = !model.partituraSession.isShowing && model.selectedInstrument == instrument
                                Button {
                                    let leavingScore = model.partituraSession.isShowing
                                    if leavingScore {
                                        model.partituraSession.toggle()
                                    }
                                    model.setSelectedInstrument(instrument)
                                    if leavingScore {
                                        dismiss()
                                    }
                                } label: {
                                    InstrumentPickerIcon(kind: instrument)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 40)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(selected ? AppTheme.accent : Color.primary)
                                .background {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selected ? AppTheme.accent.opacity(0.18) : Color.secondary.opacity(0.12))
                                }
                                .accessibilityLabel(instrument.displayName)
                                .accessibilityAddTraits(selected ? [.isSelected] : [])
                            }
                            if model.partituraSession.hasVersions {
                                let selected = model.partituraSession.isShowing
                                Button {
                                    model.partituraSession.toggle()
                                    dismiss()
                                } label: {
                                    Image(systemName: "music.quarternote.3")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 26, height: 26)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 40)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(selected ? AppTheme.accent : Color.primary)
                                .background {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selected ? AppTheme.accent.opacity(0.18) : Color.secondary.opacity(0.12))
                                }
                                .accessibilityLabel("Partitura")
                                .accessibilityAddTraits(selected ? [.isSelected] : [])
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    }
                }

                Section("Tempo") {
                    HStack(spacing: 12) {
                        Button {
                            model.setMetronomeBeats(model.metronomeBeatsPerMeasure - 1)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.metronomeBeatsPerMeasure <= MetronomeMeter.minBeats)
                        .accessibilityLabel("Menos batidas no compasso")

                        Text("\(model.metronomeBeatsPerMeasure)")
                            .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                            .frame(minWidth: 40)
                            .accessibilityLabel("\(model.metronomeBeatsPerMeasure) batidas por compasso")

                        Button {
                            model.setMetronomeBeats(model.metronomeBeatsPerMeasure + 1)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.metronomeBeatsPerMeasure >= MetronomeMeter.maxBeats)
                        .accessibilityLabel("Mais batidas no compasso")

                        Spacer()

                        Button {
                            model.toggleMetronome()
                        } label: {
                            Image(systemName: model.metronome.isRunning ? "stop.fill" : "play.fill")
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppTheme.accent)
                        .foregroundStyle(.black)
                        .accessibilityLabel(model.metronome.isRunning ? "Parar metrônomo" : "Iniciar metrônomo")
                    }

                    HStack(spacing: 10) {
                        ForEach(1...model.metronomeBeatsPerMeasure, id: \.self) { beat in
                            let isCurrent = model.metronome.currentBeat == beat
                            let isDownbeat = MetronomeMeter.isDownbeat(beat)
                            Circle()
                                .fill(isCurrent ? AppTheme.accent : Color.secondary.opacity(isDownbeat ? 0.42 : 0.22))
                                .frame(width: isDownbeat ? 12 : 10, height: isDownbeat ? 12 : 10)
                                .scaleEffect(isCurrent ? 1.18 : 1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .animation(.easeOut(duration: 0.08), value: model.metronome.currentBeat)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Batidas do compasso")

                    HStack(spacing: 10) {
                        Button {
                            model.setMetronomeBPM(model.metronomeBPM - 1)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.metronomeBPM <= 40)
                        .accessibilityLabel("Diminuir BPM")

                        Slider(
                            value: Binding(
                                get: { Double(model.metronomeBPM) },
                                set: { model.setMetronomeBPM(Int($0.rounded())) }
                            ),
                            in: 40...240,
                            step: 1
                        )

                        Button {
                            model.setMetronomeBPM(model.metronomeBPM + 1)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.metronomeBPM >= 240)
                        .accessibilityLabel("Aumentar BPM")
                    }

                    Text("\(model.metronomeBPM) BPM")
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)

                    Button("Tap tempo") {
                        model.tapTempo()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Definir BPM tocando no ritmo")
                }

                Section("Leitura") {
                    Picker("Modo", selection: readingModeBinding) {
                        Text("Completa").tag(ReaderContentMode.full)
                        Text("Só letra").tag(ReaderContentMode.lyricsOnly)
                        Text("Só acordes").tag(ReaderContentMode.chordsOnly)
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Button {
                            model.decreaseFont()
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.fontSize <= AppViewModel.minFontSize)

                        Spacer()

                        VStack(spacing: 2) {
                            Text("\(Int(model.fontSize)) pt")
                                .font(.title2.weight(.semibold).monospacedDigit())
                            Text("Fonte")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            model.increaseFont()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.fontSize >= AppViewModel.maxFontSize)
                    }

                    Toggle(isOn: Binding(
                        get: { !model.hideChordDiagrams },
                        set: { model.setHideChordDiagrams(!$0) }
                    )) {
                        Label("Diagramas", systemImage: "square.grid.2x2")
                    }

                    Toggle(isOn: Binding(
                        get: { !model.hideTablature },
                        set: { model.setHideTablature(!$0) }
                    )) {
                        Label("Tablatura", systemImage: "guitars")
                    }

                    Toggle(isOn: Binding(
                        get: { model.simplifyChords },
                        set: { model.setSimplifyChords($0) }
                    )) {
                        Label("Simplificar acordes", systemImage: "music.note")
                    }

                    Toggle("Auto-scroll", isOn: Binding(
                        get: { model.isAutoScrolling },
                        set: { model.isAutoScrolling = $0 }
                    ))
                    HStack {
                        Text("Velocidade")
                        Slider(
                            value: Binding(
                                get: { model.scrollSpeed },
                                set: { model.setScrollSpeed($0) }
                            ),
                            in: 0.4...3.0,
                            step: 0.1
                        )
                        Text(String(format: "%.1f×", model.scrollSpeed))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }

                Section("Presets") {
                    Button {
                        applyStudyPreset()
                    } label: {
                        Label("Estudo", systemImage: "book")
                    }
                    Button {
                        applyStagePreset()
                    } label: {
                        Label("Palco", systemImage: "music.mic")
                    }
                }

                Section("Música") {
                    Button {
                        model.toggleFavoriteCurrentSong()
                    } label: {
                        Label(
                            model.isFavoriteCurrentSong ? "Favoritada" : "Favoritar",
                            systemImage: model.isFavoriteCurrentSong ? "heart.fill" : "heart"
                        )
                    }

                    AddToPlaylistMenu(model: model, presentation: .labeled)

                    TextField(
                        "Nota (ex.: entrar baixo no refrão)",
                        text: Binding(
                            get: { model.currentSongNote },
                            set: { model.setCurrentSongNote($0) }
                        ),
                        axis: .vertical
                    )
                    .lineLimit(1...3)

                    if let exportText = model.currentSongExportText() {
                        ShareLink(item: exportText) {
                            Label("Compartilhar cifra (texto)", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                Section {
                    Toggle(isOn: $keepDisplayAwake) {
                        Label("Manter tela ligada", systemImage: "sun.max")
                    }
                } footer: {
                    Text("Impede que a tela hiberne enquanto o app estiver em primeiro plano.")
                }

                Section {
                    Button {
                        model.isControlsPresented = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(350))
                            model.selectedTab = .tuner
                        }
                    } label: {
                        Label("Afinador", systemImage: "tuningfork")
                    }
                }
            }
            .navigationTitle("Controles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    private var transposeCaption: String {
        if model.transposeSemitones == 0 { return "Original" }
        let value = model.transposeSemitones
        return value > 0 ? "Tom +\(value)" : "Tom \(value)"
    }

    private var readingModeBinding: Binding<ReaderContentMode> {
        Binding(
            get: {
                if model.hideChords { return .lyricsOnly }
                if model.contentMode == .chordsOnly { return .chordsOnly }
                return .full
            },
            set: { mode in
                switch mode {
                case .full:
                    model.setHideChords(false)
                    model.setChordsOnly(false)
                case .lyricsOnly:
                    model.setChordsOnly(false)
                    model.setHideChords(true)
                case .chordsOnly:
                    model.setChordsOnly(true)
                }
            }
        )
    }

    private func applyStudyPreset() {
        model.setHideChordDiagrams(false)
        model.setHideTablature(false)
        model.setHideChords(false)
        model.setChordsOnly(false)
        model.setSimplifyChords(false)
    }

    private func applyStagePreset() {
        model.setHideChordDiagrams(true)
        model.setHideTablature(true)
        model.setChordsOnly(true)
        keepDisplayAwake = true
    }
}
