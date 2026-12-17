import SwiftUI
import UIKit

struct TunerSheetView: View {
    @Bindable var engine: TunerEngine
    var embedded: Bool = false
    @Environment(\.dismiss) private var dismiss
    @State private var selectedStringID: String?

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .center, spacing: 12) {
                    Text("Afinador")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)
                    Spacer(minLength: 0)
                    if !embedded {
                        Button("Fechar") { dismiss() }
                            .font(.body.weight(.semibold))
                    }
                }

                Spacer(minLength: 0)

                VStack(spacing: 18) {
                    gauge
                        .frame(height: 220)
                        .frame(maxWidth: .infinity)

                    Text(engine.noteName)
                        .font(.system(size: 92, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(noteColor)
                        .shadow(color: showsInTune ? AppTheme.accent.opacity(0.45) : .clear, radius: 18)
                        .contentTransition(.identity)
                        .frame(maxWidth: .infinity)
                        .animation(.easeOut(duration: 0.12), value: showsInTune)

                    Text(statusCaption)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(showsInTune ? AppTheme.accent : .secondary)
                        .frame(maxWidth: .infinity)

                    Text(pitchCaption)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.62))
                        .frame(maxWidth: .infinity)

                    stringReference
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !embedded { engine.start() }
        }
        .onDisappear {
            if !embedded { engine.stop() }
        }
    }

    private var selectedString: GuitarString? {
        guard let selectedStringID else { return nil }
        return Self.guitarStrings.first { $0.id == selectedStringID }
    }

    /// Needle and “no tom” follow the tapped string. The big note stays the note that was heard.
    private var showsInTune: Bool {
        if let target = selectedString {
            return engine.isClose(to: target.frequency)
        }
        return engine.isInTune
    }

    private var tuningCents: Double {
        if let target = selectedString {
            return engine.cents(relativeTo: target.frequency) ?? 0
        }
        return engine.cents
    }

    private var needlePosition: Double {
        if let target = selectedString {
            return engine.gaugePosition(relativeTo: target.frequency)
        }
        return engine.hasSignal ? engine.gaugePosition : 0
    }

    private var gauge: some View {
        TunerGauge(
            position: needlePosition,
            isInTune: showsInTune,
            hasSignal: engine.hasSignal
        )
        // Remount on note change so the needle snaps (no arc sweep through intermediates).
        .id("\(engine.noteName)-\(engine.octave ?? -1)")
        .animation(
            .interactiveSpring(response: 0.18, dampingFraction: 0.86, blendDuration: 0),
            value: needlePosition
        )
    }

    private var statusCaption: String {
        if engine.permissionDenied {
            return engine.errorMessage ?? "Microfone negado."
        }
        if let errorMessage = engine.errorMessage {
            return errorMessage
        }
        if !engine.hasSignal {
            return engine.isRunning ? "Toque uma corda" : "Iniciando microfone"
        }
        if showsInTune {
            return "No tom"
        }
        if tuningCents < 0 {
            return "Aumente a frequência"
        }
        return "Diminua a frequência"
    }

    private var pitchCaption: String {
        guard engine.hasSignal, let octave = engine.octave, let frequency = engine.frequency else {
            return "— Hz"
        }
        let hz = frequency.formatted(.number.precision(.fractionLength(1)))
        return "\(engine.noteName)\(octave)  ·  \(hz) Hz"
    }

    /// Standard guitar tuning, low to high, so the page has a target besides the needle.
    private var stringReference: some View {
        VStack(alignment: .leading, spacing: 8) {
            if engine.permissionDenied {
                Button("Abrir Ajustes") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    UIApplication.shared.open(url)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.accent)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
            }

            Text(selectedString.map { "Alvo \($0.note)\($0.octave)" } ?? "Toque uma corda para fixar o alvo")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach(Self.guitarStrings) { string in
                    let isSelected = selectedStringID == string.id
                    let matchesHeard = selectedStringID == nil
                        && engine.hasSignal
                        && engine.noteName == string.note
                        && engine.octave == string.octave
                    let inTune = isSelected && engine.isClose(to: string.frequency)
                    let filled = inTune || matchesHeard
                    Button {
                        selectedStringID = isSelected ? nil : string.id
                    } label: {
                        VStack(spacing: 2) {
                            Text(string.note)
                                .font(.callout.weight(.semibold))
                            Text("\(string.octave)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(filled ? Color.black.opacity(0.7) : Color.white.opacity(0.45))
                        }
                        .foregroundStyle(filled ? Color.black.opacity(0.9) : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(filled ? AppTheme.accent : Color.white.opacity(0.06))
                        }
                        .overlay {
                            if isSelected && !inTune {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(AppTheme.accent, lineWidth: 1.5)
                            }
                        }
                    }
                    .buttonStyle(.interactiveCard(cornerRadius: 12))
                    .accessibilityLabel("Corda \(string.note) \(string.octave)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private struct GuitarString: Identifiable {
        let note: String
        let octave: Int
        let semitone: Int
        var id: String { "\(note)\(octave)" }

        /// Equal temperament, A4 = 440. MIDI C4 is 60, so octave 4 starts at `(octave + 1) * 12`.
        var frequency: Double {
            let midi = Double((octave + 1) * 12 + semitone)
            return 440 * pow(2, (midi - 69) / 12)
        }
    }

    private static let guitarStrings: [GuitarString] = [
        GuitarString(note: "E", octave: 2, semitone: 4),
        GuitarString(note: "A", octave: 2, semitone: 9),
        GuitarString(note: "D", octave: 3, semitone: 2),
        GuitarString(note: "G", octave: 3, semitone: 7),
        GuitarString(note: "B", octave: 3, semitone: 11),
        GuitarString(note: "E", octave: 4, semitone: 4),
    ]

    private var noteColor: Color {
        if showsInTune {
            return AppTheme.accent
        }
        if engine.hasSignal {
            return .primary
        }
        return .secondary.opacity(0.55)
    }
}

/// Semicircle tachometer: left = flat, center = in tune, right = sharp.
/// `Animatable` lets SwiftUI interpolate `position` so the needle sweeps the arc.
private struct TunerGauge: View, @MainActor Animatable {
    var position: Double
    var isInTune: Bool
    var hasSignal: Bool

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            Canvas { context, canvasSize in
                // Keep stroke (10pt) + outer ticks inside the canvas so the arc crown isn't clipped.
                let topInset: CGFloat = 12
                let bottomInset: CGFloat = 18
                let sideInset: CGFloat = 14
                let radius = min(
                    (canvasSize.width - sideInset * 2) / 2,
                    canvasSize.height - topInset - bottomInset
                )
                let center = CGPoint(
                    x: canvasSize.width / 2,
                    y: topInset + radius
                )

                drawArcTrack(context: context, center: center, radius: radius)
                drawTicks(context: context, center: center, radius: radius)
                drawNeedle(
                    context: context,
                    center: center,
                    radius: radius,
                    position: position
                )
                drawHub(context: context, center: center)
            }
            .overlay(alignment: .bottom) {
                HStack {
                    Text("♭")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("♯")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, size.width * 0.08)
                .padding(.bottom, 2)
            }
        }
    }

    private func drawArcTrack(context: GraphicsContext, center: CGPoint, radius: CGFloat) {
        // SwiftUI Path angles: 0° = right, increasing clockwise (90° = down, 270° = up).
        var track = Path()
        track.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(180),
            endAngle: .degrees(360),
            clockwise: true
        )
        context.stroke(
            track,
            with: .color(.white.opacity(0.12)),
            style: StrokeStyle(lineWidth: 10, lineCap: .round)
        )

        // In-tune green zone near top center (±8 cents ≈ ±16% of ±50 span).
        var zone = Path()
        zone.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(270 - 14),
            endAngle: .degrees(270 + 14),
            clockwise: true
        )
        context.stroke(
            zone,
            with: .color(AppTheme.accent.opacity(isInTune ? 0.85 : 0.35)),
            style: StrokeStyle(lineWidth: 10, lineCap: .round)
        )
    }

    private func drawTicks(context: GraphicsContext, center: CGPoint, radius: CGFloat) {
        for i in 0...10 {
            let t = Double(i) / 10
            // Flat (−1) at 180°, center at 270°, sharp (+1) at 360°.
            let angle = Angle.degrees(180 + t * 180)
            let outer = point(center: center, radius: radius + 2, angle: angle)
            let inner = point(
                center: center,
                radius: radius - (i == 5 ? 18 : 12),
                angle: angle
            )
            var tick = Path()
            tick.move(to: inner)
            tick.addLine(to: outer)
            let isCenter = i == 5
            context.stroke(
                tick,
                with: .color(isCenter ? AppTheme.accent.opacity(0.9) : .white.opacity(0.28)),
                style: StrokeStyle(lineWidth: isCenter ? 2.5 : 1.5, lineCap: .round)
            )
        }
    }

    private func drawNeedle(
        context: GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        position: Double
    ) {
        let clamped = max(-1, min(1, position))
        let angle = Angle.degrees(270 + clamped * 90)
        let tip = point(center: center, radius: radius - 22, angle: angle)
        var needle = Path()
        needle.move(to: center)
        needle.addLine(to: tip)

        let color: Color = {
            if !hasSignal { return .secondary.opacity(0.35) }
            if isInTune { return AppTheme.accent }
            return .primary.opacity(0.85)
        }()

        context.stroke(
            needle,
            with: .color(color),
            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
        )
    }

    private func drawHub(context: GraphicsContext, center: CGPoint) {
        let hub = Path(ellipseIn: CGRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14))
        context.fill(hub, with: .color(isInTune ? AppTheme.accent : .white.opacity(0.7)))
        let rim = Path(ellipseIn: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20))
        context.stroke(rim, with: .color(.white.opacity(0.2)), lineWidth: 1)
    }

    /// Maps SwiftUI Path angles (clockwise from +x) into view coordinates.
    private func point(center: CGPoint, radius: CGFloat, angle: Angle) -> CGPoint {
        CGPoint(
            x: center.x + CGFloat(cos(angle.radians)) * radius,
            y: center.y + CGFloat(sin(angle.radians)) * radius
        )
    }
}
