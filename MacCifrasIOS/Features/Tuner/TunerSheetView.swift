import SwiftUI
import UIKit

struct TunerSheetView: View {
    @Bindable var engine: TunerEngine
    var embedded: Bool = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                gauge
                statusRow
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.canvas.ignoresSafeArea())
            .navigationTitle("Afinador")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Fechar") { dismiss() }
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        engine.isInTune ? AppTheme.accent.opacity(0.35) : Color.clear,
                        lineWidth: 2
                    )
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .animation(.easeOut(duration: 0.2), value: engine.isInTune)
            }
        }
        .onAppear {
            if !embedded { engine.start() }
        }
        .onDisappear {
            if !embedded { engine.stop() }
        }
    }

    private var needlePosition: Double {
        engine.hasSignal ? engine.gaugePosition : 0
    }

    private var gauge: some View {
        VStack(spacing: 6) {
            TunerGauge(
                position: needlePosition,
                isInTune: engine.isInTune,
                hasSignal: engine.hasSignal
            )
            .frame(height: 200)
            .padding(.top, 12)
            // Remount on note change so the needle snaps (no arc sweep through intermediates).
            .id("\(engine.noteName)-\(engine.octave ?? -1)")
            .animation(
                .interactiveSpring(response: 0.18, dampingFraction: 0.86, blendDuration: 0),
                value: needlePosition
            )

            Text(engine.noteName)
                .font(.system(size: 72, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(noteColor)
                .shadow(color: engine.isInTune ? AppTheme.accent.opacity(0.45) : .clear, radius: 18)
                .animation(.easeOut(duration: 0.12), value: engine.isInTune)
                .contentTransition(.identity)

            HStack(spacing: 10) {
                if let octave = engine.octave, engine.hasSignal {
                    Text("oitava \(octave)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                if let frequency = engine.frequency, engine.hasSignal {
                    Text("\(frequency, format: .number.precision(.fractionLength(1))) Hz")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 16)
        }
        .padding(.vertical, 8)
    }

    private var statusRow: some View {
        Group {
            if engine.permissionDenied {
                VStack(spacing: 12) {
                    Text(engine.errorMessage ?? "Microfone negado.")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)

                    Button("Abrir Ajustes") {
                        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                        UIApplication.shared.open(url)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.accent)
                    .foregroundStyle(.black)
                }
                .frame(maxWidth: .infinity)
            } else if let errorMessage = engine.errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            } else if !engine.hasSignal {
                Text(engine.isRunning ? "Toque uma corda…" : "Iniciando microfone…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if engine.isInTune {
                Text("No tom")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
            } else if engine.cents < 0 {
                Text("Aumente a frequência")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("Diminua a frequência")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 16)
        .frame(minHeight: 28)
    }

    private var noteColor: Color {
        if engine.isInTune {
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
