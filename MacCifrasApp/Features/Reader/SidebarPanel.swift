import SwiftUI
import MacCifrasCore

struct SidebarPanel: View {
    @Bindable var model: AppViewModel

    var body: some View {
        Group {
            if model.song != nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        controlBlock(title: "Tom", systemImage: "music.note") {
                            transposeControls
                        }

                        controlBlock(title: "Colunas", systemImage: "rectangle.split.3x1") {
                            Picker("Colunas", selection: $model.columnCount) {
                                Text("1").tag(1)
                                Text("2").tag(2)
                                Text("3").tag(3)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .help("Atalhos: 1, 2 e 3")
                        }

                        controlBlock(title: "Instrumento", systemImage: "guitars") {
                            Picker("Instrumento", selection: $model.selectedInstrument) {
                                ForEach(model.instrumentsForPicker) { instrument in
                                    Text(instrument.displayName).tag(instrument)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        controlBlock(title: "Exibição", systemImage: "eye") {
                            Toggle(isOn: $model.hideTablature) {
                                Label("Ocultar tablaturas", systemImage: "guitars")
                            }
                            .toggleStyle(.switch)
                            .help("Esconde blocos de tablatura da cifra (Tab)")
                        }

                        controlBlock(title: "Texto", systemImage: "textformat.size") {
                            fontControls
                        }
                    }
                    .padding(16)
                }
            } else {
                ContentUnavailableView {
                    Label("Controles", systemImage: "slider.horizontal.3")
                } description: {
                    Text("Abra uma cifra para ajustar tom, colunas e tamanho do texto.")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Controles")
    }

    private var transposeControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.displayedKey.isEmpty ? "—" : model.displayedKey)
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(transposeCaption)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(model.transposeSemitones == 0 ? .secondary : .primary)
            }

            HStack(spacing: 8) {
                Button {
                    model.transpose(-1)
                } label: {
                    Image(systemName: "minus")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                }
                .buttonStyle(.bordered)
                .help("Diminuir meio tom (−)")

                Button("Original") {
                    model.resetTranspose()
                }
                .buttonStyle(.bordered)
                .disabled(model.transposeSemitones == 0)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .help("Tom original (0)")

                Button {
                    model.transpose(1)
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                }
                .buttonStyle(.bordered)
                .help("Aumentar meio tom (+)")
            }
            .controlSize(.large)
        }
    }

    private var fontControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("A")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(model.fontSize)) pt")
                    .font(.subheadline.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("A")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Slider(
                value: Binding(
                    get: { model.fontSize },
                    set: { model.fontSize = $0.rounded() }
                ),
                in: 11...28,
                step: 1
            )
            .controlSize(.small)
            .help("Tamanho do texto (⌘+ / ⌘−)")

            HStack(spacing: 8) {
                Button {
                    model.decreaseFont()
                } label: {
                    Image(systemName: "textformat.size.smaller")
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                }
                .buttonStyle(.bordered)
                .help("Diminuir texto (⌘-)")

                Button {
                    model.increaseFont()
                } label: {
                    Image(systemName: "textformat.size.larger")
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                }
                .buttonStyle(.bordered)
                .help("Aumentar texto (⌘+)")
            }
            .controlSize(.regular)
        }
    }

    private var transposeCaption: String {
        if model.transposeSemitones == 0 {
            return "original"
        }
        let value = model.transposeSemitones
        return value > 0 ? "+\(value)" : "\(value)"
    }

    @ViewBuilder
    private func controlBlock<Content: View>(
        title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .imageScale(.small)

            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Don't stack Liquid Glass on the system sidebar glass.
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.white.opacity(0.04))
        }
    }
}
