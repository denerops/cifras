import MacCifrasCore
import SwiftUI

struct ReaderControlsView: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Tom") {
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
                            Text("\(model.transposeSemitones >= 0 ? "+" : "")\(model.transposeSemitones)")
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
                }

                Section("Leitura") {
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

                    Button("Tamanho original") {
                        model.resetFontSize()
                    }
                    .disabled(model.fontSize == AppViewModel.defaultFontSize)

                    Toggle(isOn: Binding(
                        get: { model.hideChords },
                        set: { model.setHideChords($0) }
                    )) {
                        Label("Ocultar cifra", systemImage: "music.note.list")
                    }

                    Toggle(isOn: Binding(
                        get: { model.hideTablature },
                        set: { model.setHideTablature($0) }
                    )) {
                        Label("Ocultar tablaturas", systemImage: "guitars")
                    }
                }

                if model.instrumentsForPicker.count > 1 {
                    Section("Instrumento") {
                        Picker("Instrumento", selection: Binding(
                            get: { model.selectedInstrument },
                            set: { model.setSelectedInstrument($0) }
                        )) {
                            ForEach(model.instrumentsForPicker, id: \.self) { instrument in
                                Label(instrument.displayName, systemImage: instrument.systemImage)
                                    .labelStyle(.iconOnly)
                                    .tag(instrument)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Section("Auto-scroll") {
                    Toggle("Ativo", isOn: Binding(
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

                Section("Metrônomo") {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(model.metronome.beatPulse ? AppTheme.accent : Color.secondary.opacity(0.25))
                            .frame(width: 14, height: 14)
                            .animation(.easeOut(duration: 0.08), value: model.metronome.beatPulse)

                        Text("\(model.metronomeBPM) BPM")
                            .font(.title3.monospacedDigit().weight(.semibold))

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

                    Slider(
                        value: Binding(
                            get: { Double(model.metronomeBPM) },
                            set: { model.setMetronomeBPM(Int($0.rounded())) }
                        ),
                        in: 40...240,
                        step: 1
                    )
                }

                Section("Playlist") {
                    AddToPlaylistMenu(model: model, presentation: .labeled)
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
                            model.isTunerPresented = true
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
}
