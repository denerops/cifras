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

                        controlBlock(title: "Instrumento", systemImage: "guitars") {
                            instrumentControls
                        }

                        controlBlock(title: "Exibição", systemImage: "eye") {
                            displayControls
                        }

                        controlBlock(title: "Layout", systemImage: "rectangle.split.3x1") {
                            layoutControls
                        }

                        controlBlock(title: "Texto", systemImage: "textformat.size") {
                            fontControls
                        }

                        controlBlock(title: "Playlist", systemImage: "bookmark") {
                            playlistControls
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
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(transposeCaption)
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(model.transposeSemitones == 0 ? .secondary : AppTheme.chord)

                if !model.displayedKey.isEmpty {
                    Text(model.displayedKey)
                        .font(.title3.weight(.semibold).monospaced())
                        .foregroundStyle(.primary)
                }

                Spacer(minLength: 0)
            }

            if let song = model.song, song.capo > 0 {
                Text("Capo \(song.capo)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(.white.opacity(0.08)))
            }

            HStack(spacing: 8) {
                Button {
                    model.transpose(-1)
                } label: {
                    Image(systemName: "minus")
                }
                .help("Diminuir meio tom (−)")

                Button {
                    model.resetTranspose()
                } label: {
                    Text("Original")
                }
                .disabled(model.transposeSemitones == 0)
                .help("Tom original (0)")

                Button {
                    model.transpose(1)
                } label: {
                    Image(systemName: "plus")
                }
                .help("Aumentar meio tom (+)")
            }
            .buttonStyle(SidebarBarButtonStyle())
        }
    }

    private var displayControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            trailingSwitch(
                isOn: hideChordDiagramsBinding,
                title: "Ocultar diagramas",
                systemImage: "square.grid.2x2",
                help: "Esconde ou mostra os diagramas de todos os acordes ao lado da cifra"
            )

            trailingSwitch(
                isOn: hideChordsBinding,
                title: "Ocultar cifra",
                systemImage: "music.note.list",
                help: "Esconde os acordes e deixa só a letra"
            )

            trailingSwitch(
                isOn: Binding(
                    get: { model.contentMode == .chordsOnly },
                    set: { model.setChordsOnly($0) }
                ),
                title: "Só acordes",
                systemImage: "music.quarternote.3",
                help: "Mostra só a linha de acordes, sem a letra"
            )

            trailingSwitch(
                isOn: hideTablatureBinding,
                title: "Ocultar tablaturas",
                systemImage: "guitars",
                help: "Esconde blocos de tablatura em todas as cifras (Tab)"
            )

            trailingSwitch(
                isOn: Binding(
                    get: { model.simplifyChords },
                    set: { model.setSimplifyChords($0) }
                ),
                title: "Acordes simplificados",
                systemImage: "music.note",
                help: "Mostra tríades simples (A7 → A, C#m7 → C#m)"
            )

            keepDisplayAwakeToggle

            if let hint = model.capoPlayHint {
                Text(hint)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let song = model.song, song.capo > 0 {
                Text("Capo na casa \(song.capo)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var playlistControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            AddToPlaylistMenu(model: model, presentation: .labeled)
                .buttonStyle(.bordered)

            Button {
                model.toggleFavoriteCurrentSong()
            } label: {
                Label(
                    model.isFavoriteCurrentSong ? "Favoritada" : "Favoritar",
                    systemImage: model.isFavoriteCurrentSong ? "heart.fill" : "heart"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(model.currentStoredSongID == nil)
            .accessibilityLabel(model.isFavoriteCurrentSong ? "Remover dos favoritos" : "Adicionar aos favoritos")

            Button {
                model.copyCurrentSongExportText()
            } label: {
                Label("Copiar cifra", systemImage: "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(model.song == nil)
            .help("Copia a cifra com o tom atual")
            .accessibilityLabel("Copiar cifra para a área de transferência")
        }
    }

    private var instrumentControls: some View {
        HStack(spacing: 8) {
            ForEach(model.instrumentsForPicker) { instrument in
                let selected = model.selectedInstrument == instrument
                Button {
                    model.setSelectedInstrument(instrument)
                } label: {
                    InstrumentPickerIcon(kind: instrument)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                }
                .buttonStyle(InstrumentChipButtonStyle(isSelected: selected))
                .help(instrument.displayName)
                .accessibilityLabel(instrument.displayName)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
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

            HStack(spacing: 8) {
                Button {
                    model.decreaseFont()
                } label: {
                    Image(systemName: "textformat.size.smaller")
                }
                .help("Diminuir texto (⌘-)")

                Button {
                    model.increaseFont()
                } label: {
                    Image(systemName: "textformat.size.larger")
                }
                .help("Aumentar texto (⌘+)")
            }
            .buttonStyle(SidebarBarButtonStyle())
        }
    }

    private var metronomeControls: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Button {
                    model.setMetronomeBeats(model.metronomeBeatsPerMeasure - 1)
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(SidebarIconButtonStyle())
                .disabled(model.metronomeBeatsPerMeasure <= MetronomeMeter.minBeats)
                .help("Menos batidas no compasso")

                Text("\(model.metronomeBeatsPerMeasure)")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(minWidth: 36)
                    .accessibilityLabel("\(model.metronomeBeatsPerMeasure) batidas por compasso")

                Button {
                    model.setMetronomeBeats(model.metronomeBeatsPerMeasure + 1)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(SidebarIconButtonStyle())
                .disabled(model.metronomeBeatsPerMeasure >= MetronomeMeter.maxBeats)
                .help("Mais batidas no compasso")

                Spacer(minLength: 8)

                Button {
                    model.toggleMetronome()
                } label: {
                    Image(systemName: model.metronome.isRunning ? "stop.fill" : "play.fill")
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.borderedProminent)
                .help(model.metronome.isRunning ? "Parar metrônomo" : "Iniciar metrônomo")
            }

            MetronomeBeatDotsView(
                beatCount: model.metronomeBeatsPerMeasure,
                currentBeat: model.metronome.currentBeat,
                isRunning: model.metronome.isRunning
            )
            .frame(maxWidth: .infinity)

            HStack(spacing: 8) {
                Button {
                    model.setMetronomeBPM(model.metronomeBPM - 1)
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(SidebarIconButtonStyle())
                .disabled(model.metronomeBPM <= 40)
                .help("Diminuir BPM")

                Slider(
                    value: Binding(
                        get: { Double(model.metronomeBPM) },
                        set: { model.setMetronomeBPM(Int($0.rounded())) }
                    ),
                    in: 40...240,
                    step: 1
                )
                .controlSize(.small)

                Button {
                    model.setMetronomeBPM(model.metronomeBPM + 1)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(SidebarIconButtonStyle())
                .disabled(model.metronomeBPM >= 240)
                .help("Aumentar BPM")
            }

            Text("\(model.metronomeBPM) BPM")
                .font(.subheadline.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)

            Button {
                model.tapTempo()
            } label: {
                Label("Tap tempo", systemImage: "hand.tap")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .help("Toque no ritmo para definir o BPM")
            .accessibilityLabel("Definir BPM tocando no ritmo")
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
            return "Original"
        }
        let value = model.transposeSemitones
        return value > 0 ? "Tom +\(value)" : "Tom \(value)"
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

    private var hideChordDiagramsBinding: Binding<Bool> {
        Binding(
            get: { model.hideChordDiagrams },
            set: { model.setHideChordDiagrams($0) }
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

/// Equal-size chip so SF Symbols and text share the same background.
private struct SidebarBarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .imageScale(.medium)
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.7))
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(fillOpacity(pressed: configuration.isPressed)))
            }
    }

    private func fillOpacity(pressed: Bool) -> Double {
        if !isEnabled { return 0.05 }
        return pressed ? 0.16 : 0.10
    }
}

private struct SidebarIconButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .imageScale(.medium)
            .frame(width: 28, height: 28)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.7))
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(fillOpacity(pressed: configuration.isPressed)))
            }
    }

    private func fillOpacity(pressed: Bool) -> Double {
        if !isEnabled { return 0.05 }
        return pressed ? 0.16 : 0.10
    }
}

private struct InstrumentChipButtonStyle: ButtonStyle {
    var isSelected: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(isSelected ? AppTheme.accent : Color.primary)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? AppTheme.accent.opacity(configuration.isPressed ? 0.26 : 0.18)
                            : Color.white.opacity(fillOpacity(pressed: configuration.isPressed))
                    )
            }
    }

    private func fillOpacity(pressed: Bool) -> Double {
        if !isEnabled { return 0.05 }
        return pressed ? 0.16 : 0.10
    }
}
