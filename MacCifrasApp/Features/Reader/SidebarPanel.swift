import AppKit
import SwiftUI
import MacCifrasCore

/// Trailing reader inspector: Ensaio → Tempo → Leitura.
struct ReaderControlsInspector: View {
    @Bindable var model: AppViewModel
    var onClose: () -> Void = {}
    @AppStorage(KeepDisplayAwake.storageKey) private var keepDisplayAwake = false

    private let panelWidth: CGFloat = 304

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.35)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ensaioZone
                    sectionDivider
                    tempoZone
                    sectionDivider
                    leituraZone
                    sectionDivider
                    presetsRow
                    keepAwakeRow
                }
                .padding(16)
            }
        }
        .frame(width: panelWidth)
        .frame(maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.35), radius: 28, y: 10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .controlSize(.regular)
        .onExitCommand(perform: onClose)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            if let song = model.song {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                Text("Controles")
                    .font(.headline)
            }

            Spacer(minLength: 8)

            Button {
                model.toggleFavoriteCurrentSong()
            } label: {
                Image(systemName: model.isFavoriteCurrentSong ? "heart.fill" : "heart")
                    .foregroundStyle(model.isFavoriteCurrentSong ? AppTheme.accent : .secondary)
            }
            .buttonStyle(.interactiveIcon)
            .disabled(model.currentStoredSongID == nil)
            .help(model.isFavoriteCurrentSong ? "Remover dos favoritos" : "Favoritar")
            .accessibilityLabel(model.isFavoriteCurrentSong ? "Remover dos favoritos" : "Favoritar")

            Menu {
                Section("Playlist") {
                    if model.playlists.isEmpty {
                        Text("Nenhuma playlist ainda")
                    }
                    ForEach(model.playlists) { playlist in
                        Button {
                            model.toggleCurrentSongInPlaylist(playlist.id)
                        } label: {
                            if model.playlistMembership.contains(playlist.id) {
                                Label(playlist.name, systemImage: "checkmark")
                            } else {
                                Text(playlist.name)
                            }
                        }
                    }
                }
                Divider()
                Button {
                    model.copyCurrentSongExportText()
                } label: {
                    Label("Copiar cifra", systemImage: "doc.on.doc")
                }
                .disabled(model.song == nil)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 28, height: 28)
            .help("Mais ações")
            .onAppear {
                model.refreshPlaylistMembership()
            }

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.interactiveIcon)
            .help("Fechar controles (M)")
            .accessibilityLabel("Fechar controles")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: - Ensaio

    private var ensaioZone: some View {
        VStack(alignment: .leading, spacing: 14) {
            zoneLabel("Ensaio")

            HStack(spacing: 12) {
                Button {
                    model.transpose(-1)
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(InspectorIconButtonStyle())
                .help("Diminuir meio tom (−)")

                VStack(spacing: 2) {
                    Text(model.displayedKey.isEmpty ? "—" : model.displayedKey)
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .monospaced()
                        .foregroundStyle(model.transposeSemitones == 0 ? .primary : AppTheme.chord)
                        .contentTransition(.numericText())
                    Text(transposeCaption)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)

                Button {
                    model.transpose(1)
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(InspectorIconButtonStyle())
                .help("Aumentar meio tom (+)")
            }

            Button("Tom original") {
                model.resetTranspose()
            }
            .buttonStyle(.interactivePill)
            .font(.caption.weight(.semibold))
            .foregroundStyle(model.transposeSemitones == 0 ? Color.secondary.opacity(0.55) : AppTheme.accent)
            .disabled(model.transposeSemitones == 0)
            .frame(maxWidth: .infinity)

            if let hint = model.capoPlayHint {
                Text(hint)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            if model.instrumentsForPicker.count > 1 || model.partituraSession.hasVersions {
                HStack(spacing: 6) {
                    ForEach(model.instrumentsForPicker) { instrument in
                        let selected = !model.partituraSession.isShowing && model.selectedInstrument == instrument
                        Button {
                            let leavingScore = model.partituraSession.isShowing
                            if leavingScore {
                                model.partituraSession.toggle()
                            }
                            model.setSelectedInstrument(instrument)
                            if leavingScore {
                                onClose()
                            }
                        } label: {
                            InstrumentPickerIcon(kind: instrument)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                        }
                        .buttonStyle(InspectorChipButtonStyle(isSelected: selected))
                        .help(instrument.displayName)
                        .accessibilityLabel(instrument.displayName)
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                    if model.partituraSession.hasVersions {
                        let selected = model.partituraSession.isShowing
                        Button {
                            model.partituraSession.toggle()
                            onClose()
                        } label: {
                            Image(systemName: "music.quarternote.3")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 26, height: 26)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                        }
                        .buttonStyle(InspectorChipButtonStyle(isSelected: selected))
                        .help("Partitura")
                        .accessibilityLabel("Partitura")
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }
            }
        }
    }

    // MARK: - Tempo

    private var tempoZone: some View {
        VStack(alignment: .leading, spacing: 12) {
            zoneLabel("Tempo")

            HStack(spacing: 10) {
                Button {
                    model.toggleMetronome()
                } label: {
                    Image(systemName: model.metronome.isRunning ? "stop.fill" : "play.fill")
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.accent)
                .help(model.metronome.isRunning ? "Parar metrônomo" : "Iniciar metrônomo")

                meterStepper

                Spacer(minLength: 4)

                Text("\(model.metronomeBPM)")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .frame(minWidth: 40, alignment: .trailing)
                Text("BPM")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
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
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(InspectorIconButtonStyle())
                .disabled(model.metronomeBPM <= 40)

                InspectorTrackSlider(
                    value: Binding(
                        get: { Double(model.metronomeBPM) },
                        set: { model.setMetronomeBPM(Int($0.rounded())) }
                    ),
                    range: 40...240
                )
                .accessibilityLabel("BPM")

                Button {
                    model.setMetronomeBPM(model.metronomeBPM + 1)
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(InspectorIconButtonStyle())
                .disabled(model.metronomeBPM >= 240)
            }

            Button {
                model.tapTempo()
            } label: {
                Label("Tap tempo", systemImage: "hand.tap")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 10))
            .help("Toque no ritmo para definir o BPM")
        }
    }

    private var meterStepper: some View {
        HStack(spacing: 4) {
            Button {
                model.setMetronomeBeats(model.metronomeBeatsPerMeasure - 1)
            } label: {
                Image(systemName: "minus")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(InspectorIconButtonStyle())
            .disabled(model.metronomeBeatsPerMeasure <= MetronomeMeter.minBeats)

            Text("\(model.metronomeBeatsPerMeasure)/4")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .frame(minWidth: 36)

            Button {
                model.setMetronomeBeats(model.metronomeBeatsPerMeasure + 1)
            } label: {
                Image(systemName: "plus")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(InspectorIconButtonStyle())
            .disabled(model.metronomeBeatsPerMeasure >= MetronomeMeter.maxBeats)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.metronomeBeatsPerMeasure) batidas por compasso")
    }

    // MARK: - Leitura

    private var leituraZone: some View {
        VStack(alignment: .leading, spacing: 14) {
            zoneLabel("Leitura")

            // One visual language: label + control, stacked the same way.
            labeledRow("Conteúdo") {
                Picker("Conteúdo", selection: readingModeBinding) {
                    Text("Completa").tag(ReaderContentMode.full)
                    Text("Letra").tag(ReaderContentMode.lyricsOnly)
                    Text("Acordes").tag(ReaderContentMode.chordsOnly)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            labeledRow("Página") {
                Picker("Página", selection: scrollModeBinding) {
                    ForEach(ReaderScrollMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            if model.scrollMode == .pages {
                labeledRow("Colunas") {
                    Picker("Colunas", selection: columnCountBinding) {
                        Text("1").tag(1)
                        Text("2").tag(2)
                        Text("3").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("Atalhos: 1, 2 e 3")
                }
            }

            if model.scrollMode == .continuous {
                labeledRow("Velocidade") {
                    HStack(spacing: 8) {
                        Slider(value: scrollSpeedBinding, in: 0.4...3.0, step: 0.1)
                            .controlSize(.small)
                        Text(String(format: "%.1f×", model.scrollSpeed))
                            .font(.caption.monospacedDigit().weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                }

                Button {
                    model.toggleAutoScroll()
                } label: {
                    Label(
                        model.isAutoScrolling ? "Pausar auto-scroll" : "Auto-scroll",
                        systemImage: model.isAutoScrolling ? "pause.fill" : "play.fill"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("Atalho: S")
            }

            labeledRow("Texto") {
                HStack(spacing: 8) {
                    Text("A")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Slider(value: fontSizeBinding, in: 11...28, step: 1)
                        .controlSize(.small)
                        .help("Tamanho do texto (⌘+ / ⌘−)")
                    Text("A")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("\(Int(model.fontSize))")
                        .font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, alignment: .trailing)
                }
            }

            VStack(spacing: 0) {
                switchRow(
                    title: "Diagramas",
                    isOn: Binding(
                        get: { !model.hideChordDiagrams },
                        set: { model.setHideChordDiagrams(!$0) }
                    )
                )
                Rectangle()
                    .fill(Color.primary.opacity(0.06))
                    .frame(height: 1)
                switchRow(
                    title: "Tablatura",
                    isOn: Binding(
                        get: { !model.hideTablature },
                        set: { model.setHideTablature(!$0) }
                    )
                )
                Rectangle()
                    .fill(Color.primary.opacity(0.06))
                    .frame(height: 1)
                switchRow(
                    title: "Simplificar acordes",
                    isOn: Binding(
                        get: { model.simplifyChords },
                        set: { model.setSimplifyChords($0) }
                    )
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            }
        }
    }

    private func labeledRow<Content: View>(
        _ title: String,
        @ViewBuilder control: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            control()
        }
    }

    private func switchRow(title: String, isOn: Binding<Bool>) -> some View {
        // Label leading + switch trailing on a full-width row so every
        // switch shares the same vertical column (Toggle alone drifts).
        HStack(spacing: 12) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Presets / footer

    private var presetsRow: some View {
        HStack(spacing: 8) {
            Button {
                applyStudyPreset()
            } label: {
                Label("Estudo", systemImage: "book")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .help("Diagramas ligados, cifra completa")

            Button {
                applyStagePreset()
            } label: {
                Label("Palco", systemImage: "music.mic")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .help("Só acordes, sem diagramas, tela ligada")
        }
    }

    private var keepAwakeRow: some View {
        Toggle(isOn: $keepDisplayAwake) {
            Label("Manter tela ligada", systemImage: "sun.max")
                .font(.callout)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .help("Impede que a tela hiberne enquanto o app estiver em primeiro plano.")
    }

    // MARK: - Helpers

    private func zoneLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.bold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.6)
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 1)
            .padding(.vertical, 2)
    }

    private var transposeCaption: String {
        if model.transposeSemitones == 0 {
            return "Original"
        }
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

    private var columnCountBinding: Binding<Int> {
        Binding(
            get: { model.columnCount },
            set: { model.setColumnCount($0) }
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

// Backward-compatible name used by older call sites / previews.
typealias SidebarPanel = ReaderControlsInspector

/// Single-track slider. The system `Slider` draws the accent fill and the
/// native groove as two stacked lines inside this inspector.
private struct InspectorTrackSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>

    var body: some View {
        GeometryReader { geo in
            let knob: CGFloat = 14
            let travel = max(geo.size.width - knob, 1)
            let span = range.upperBound - range.lowerBound
            let fraction = span > 0 ? (value - range.lowerBound) / span : 0
            let x = travel * CGFloat(min(max(fraction, 0), 1))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.14))
                    .frame(height: 4)

                Capsule()
                    .fill(AppTheme.accent)
                    .frame(width: x + knob / 2, height: 4)

                Circle()
                    .fill(Color.white)
                    .frame(width: knob, height: knob)
                    .offset(x: x)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let location = min(max(gesture.location.x - knob / 2, 0), travel)
                        value = range.lowerBound + Double(location / travel) * span
                    }
            )
        }
        .frame(height: 22)
        .accessibilityElement()
        .accessibilityValue("\(Int(value.rounded()))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                value = min(range.upperBound, value.rounded() + 1)
            case .decrement:
                value = max(range.lowerBound, value.rounded() - 1)
            default:
                break
            }
        }
    }
}

// MARK: - Styles

private struct InspectorIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InspectorIconButtonBody(configuration: configuration)
    }
}

private struct InspectorIconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.5))
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(fillOpacity))
            }
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .animation(.snappy(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .onHover { hovering in
                isHovering = hovering
                if hovering, isEnabled {
                    NSCursor.pointingHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
    }

    private var fillOpacity: Double {
        if !isEnabled { return 0.04 }
        if configuration.isPressed { return 0.18 }
        if isHovering { return 0.14 }
        return 0.08
    }
}

private struct InspectorChipButtonStyle: ButtonStyle {
    var isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        InspectorChipButtonBody(configuration: configuration, isSelected: isSelected)
    }
}

private struct InspectorChipButtonBody: View {
    let configuration: ButtonStyleConfiguration
    var isSelected: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(isSelected ? AppTheme.accent : Color.primary)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(fill)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .onHover { hovering in
                isHovering = hovering
                if hovering, isEnabled {
                    NSCursor.pointingHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
    }

    private var fill: Color {
        if isSelected {
            return AppTheme.accent.opacity(configuration.isPressed ? 0.30 : (isHovering ? 0.24 : 0.18))
        }
        if !isEnabled { return Color.primary.opacity(0.04) }
        if configuration.isPressed { return Color.primary.opacity(0.16) }
        if isHovering { return Color.primary.opacity(0.12) }
        return Color.primary.opacity(0.08)
    }
}
