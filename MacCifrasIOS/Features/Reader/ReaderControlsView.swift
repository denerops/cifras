import MacCifrasCore
import SwiftUI

struct ReaderControlsView: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss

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

                    Picker("Conteúdo", selection: Binding(
                        get: { model.contentMode },
                        set: { model.setContentMode($0) }
                    )) {
                        ForEach(ReaderContentMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    Toggle("Esconder tablatura", isOn: Binding(
                        get: { model.hideTablature },
                        set: { model.setHideTablature($0) }
                    ))
                }

                if model.instrumentsForPicker.count > 1 {
                    Section("Instrumento") {
                        Picker("Instrumento", selection: Binding(
                            get: { model.selectedInstrument },
                            set: { model.setSelectedInstrument($0) }
                        )) {
                            ForEach(model.instrumentsForPicker, id: \.self) { instrument in
                                Text(instrument.displayName).tag(instrument)
                            }
                        }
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
