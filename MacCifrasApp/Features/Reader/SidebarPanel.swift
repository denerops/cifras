import SwiftUI
import MacCifrasCore

struct SidebarPanel: View {
    @Bindable var model: AppViewModel
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    var body: some View {
        Group {
            if model.song != nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        controlBlock(title: "Tom", systemImage: "music.note") {
                            transposeControls
                        }

                        controlBlock(title: "Exibição", systemImage: "eye") {
                            displayControls
                        }

                        controlBlock(title: "Playlist", systemImage: "bookmark") {
                            playlistControls
                        }

                        controlBlock(title: "Layout", systemImage: "rectangle.split.3x1") {
                            layoutControls
                        }

                        controlBlock(title: "Instrumento", systemImage: "guitars") {
                            Picker("Instrumento", selection: instrumentBinding) {
                                ForEach(model.instrumentsForPicker) { instrument in
                                    Label(instrument.displayName, systemImage: instrument.systemImage)
                                        .labelStyle(.iconOnly)
                                        .help(instrument.displayName)
                                        .tag(instrument)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        controlBlock(title: "Texto", systemImage: "textformat.size") {
                            fontControls
                        }

                        controlBlock(title: "Metrônomo", systemImage: "metronome") {
                            metronomeControls
                        }

                        controlBlock(title: "Afinador", systemImage: "tuningfork") {
                            tunerControls
                        }
                    }
                    .padding(14)
                }
            } else {
                VStack(spacing: 16) {
                    ContentUnavailableView {
                        Label("Controles", systemImage: "slider.horizontal.3")
                    } description: {
                        Text("Abra uma cifra para ajustar tom, colunas e tamanho do texto.")
                    }

                    controlBlock(title: "Tela", systemImage: "sun.max") {
                        keepDisplayAwakeToggle
                    }
                    .padding(.horizontal, 14)

                    controlBlock(title: "Afinador", systemImage: "tuningfork") {
                        tunerControls
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                }
            }
        }
        .controlSize(.regular)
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

            if let song = model.song {
                HStack(spacing: 10) {
                    if song.capo > 0 {
                        Text("Capo \(song.capo)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(.white.opacity(0.08)))
                    }
                    if !song.tuning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(song.tuning)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }

            HStack(spacing: 6) {
                Button {
                    model.transpose(-1)
                } label: {
                    Image(systemName: "minus")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .help("Diminuir meio tom (−)")

                Button {
                    model.resetTranspose()
                } label: {
                    Text("Original")
                        .frame(maxWidth: .infinity)
                }
                .disabled(model.transposeSemitones == 0)
                .help("Tom original (0)")

                Button {
                    model.transpose(1)
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .help("Aumentar meio tom (+)")
            }
            .buttonStyle(.bordered)
        }
    }

    private var displayControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            trailingSwitch(
                isOn: hideChordsBinding,
                title: "Ocultar cifra",
                systemImage: "music.note.list",
                help: "Esconde os acordes e deixa só a letra"
            )

            trailingSwitch(
                isOn: hideTablatureBinding,
                title: "Ocultar tablaturas",
                systemImage: "guitars",
                help: "Esconde blocos de tablatura em todas as cifras (Tab)"
            )

            keepDisplayAwakeToggle
        }
    }

    private var playlistControls: some View {
        AddToPlaylistMenu(model: model, presentation: .labeled)
            .buttonStyle(.bordered)
    }

    private var keepDisplayAwakeToggle: some View {
        trailingSwitch(
            isOn: $keepDisplayAwake,
            title: "Manter tela ligada",
            systemImage: "sun.max",
            help: "Impede que a tela hiberne enquanto o app estiver em primeiro plano."
        )
    }

    private func trailingSwitch(
        isOn: Binding<Bool>,
        title: String,
        systemImage: String,
        help: String
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Label(title, systemImage: systemImage)
                .labelStyle(.titleAndIcon)
                .imageScale(.small)
                .frame(maxWidth: .infinity, alignment: .leading)

            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.regular)
        }
        .help(help)
        .accessibilityElement(children: .combine)
    }

    private var layoutControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Modo", selection: scrollModeBinding) {
                ForEach(ReaderScrollMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Picker("Colunas", selection: columnCountBinding) {
                Text("1").tag(1)
                Text("2").tag(2)
                Text("3").tag(3)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(model.scrollMode == .continuous)
            .opacity(model.scrollMode == .continuous ? 0.45 : 1)
            .help(model.scrollMode == .continuous ? "Colunas só no modo Páginas" : "Atalhos: 1, 2 e 3")

            if model.scrollMode == .continuous {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Velocidade")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.1f×", model.scrollSpeed))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: scrollSpeedBinding,
                        in: 0.4...3.0,
                        step: 0.1
                    )
                    .controlSize(.small)

                    Button {
                        model.toggleAutoScroll()
                    } label: {
                        Label(
                            model.isAutoScrolling ? "Pausar scroll" : "Rolar automaticamente",
                            systemImage: model.isAutoScrolling ? "pause.fill" : "play.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .help("Atalho: S")
                }
            }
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
                value: fontSizeBinding,
                in: 11...28,
                step: 1
            )
            .controlSize(.small)
            .help("Tamanho do texto (⌘+ / ⌘−)")

            HStack(spacing: 6) {
                Button {
                    model.decreaseFont()
                } label: {
                    Image(systemName: "textformat.size.smaller")
                        .frame(maxWidth: .infinity)
                }
                .help("Diminuir texto (⌘-)")

                Button {
                    model.increaseFont()
                } label: {
                    Image(systemName: "textformat.size.larger")
                        .frame(maxWidth: .infinity)
                }
                .help("Aumentar texto (⌘+)")
            }
            .buttonStyle(.bordered)
        }
    }

    private var metronomeControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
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
                }
                .buttonStyle(.borderedProminent)
                .help(model.metronome.isRunning ? "Parar metrônomo" : "Iniciar metrônomo")
            }

            Slider(
                value: Binding(
                    get: { Double(model.metronomeBPM) },
                    set: { model.setMetronomeBPM(Int($0.rounded())) }
                ),
                in: 40...240,
                step: 1
            )
            .controlSize(.small)
        }
    }

    private var tunerControls: some View {
        Button {
            NotificationCenter.default.post(name: .macCifrasShowTuner, object: nil)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "tuningfork")
                Text("Abrir afinador")
                Spacer()
                Text("T")
                    .font(.caption.weight(.semibold).monospaced())
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .help("Afinador (T)")
    }

    private var transposeCaption: String {
        if model.transposeSemitones == 0 {
            return "original"
        }
        let value = model.transposeSemitones
        return value > 0 ? "+\(value)" : "\(value)"
    }

    private var columnCountBinding: Binding<Int> {
        Binding(
            get: { model.columnCount },
            set: { model.setColumnCount($0) }
        )
    }

    private var hideTablatureBinding: Binding<Bool> {
        Binding(
            get: { model.hideTablature },
            set: { model.setHideTablature($0) }
        )
    }

    private var hideChordsBinding: Binding<Bool> {
        Binding(
            get: { model.hideChords },
            set: { model.setHideChords($0) }
        )
    }

    private var instrumentBinding: Binding<InstrumentKind> {
        Binding(
            get: { model.selectedInstrument },
            set: { model.setSelectedInstrument($0) }
        )
    }

    private var scrollModeBinding: Binding<ReaderScrollMode> {
        Binding(
            get: { model.scrollMode },
            set: { model.setScrollMode($0) }
        )
    }

    private var scrollSpeedBinding: Binding<Double> {
        Binding(
            get: { model.scrollSpeed },
            set: { model.setScrollSpeed($0) }
        )
    }

    private var fontSizeBinding: Binding<Double> {
        Binding(
            get: { model.fontSize },
            set: { model.setFontSize($0) }
        )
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
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }
}
