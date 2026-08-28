import SwiftUI
import MacCifrasCore

struct FretboardView: View {
    let shape: ChordShape
    let title: String

    private var stringCount: Int {
        let fromInstrument = shape.instrument.stringCount
        if fromInstrument > 0 { return fromInstrument }
        return max(shape.frets.count, 4)
    }

    /// Cifra Club order is low E → high e; left → right on a vertical diagram.
    private var fretValues: [Int?] {
        let parsed: [Int?] = shape.frets.prefix(stringCount).map { token in
            let t = token.uppercased()
            if t == "X" { return nil }
            return Int(t)
        }
        var values = parsed
        while values.count < stringCount { values.append(nil) }
        return Array(values.prefix(stringCount))
    }

    private var baseFret: Int {
        let played = fretValues.compactMap { $0 }.filter { $0 > 0 }
        guard let minFret = played.min(), minFret > 1, (played.max() ?? 0) > 4 else {
            return 1
        }
        return minFret
    }

    private var displayFrets: Int {
        let played = fretValues.compactMap { $0 }
        let maxFret = played.max() ?? 0
        let relativeMax = max(0, maxFret - baseFret + 1)
        if relativeMax <= 4 { return 4 }
        return min(relativeMax, 6)
    }

    var body: some View {
        if shape.instrument == .keyboard {
            KeyboardKeysView(shape: shape, title: title)
        } else {
            VStack(spacing: 10) {
                Text(title)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(AppTheme.chord)

                canvas

                Text(shape.instrument.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(minWidth: 120)
        }
    }

    private var canvas: some View {
        let strings = stringCount
        let frets = displayFrets
        let start = baseFret
        let stringPitch: CGFloat = 20
        let fretPitch: CGFloat = 26
        let topPad: CGFloat = 10
        let sidePad: CGFloat = start == 1 ? 16 : 24
        let markerPad: CGFloat = 30
        let width = sidePad * 2 + stringPitch * CGFloat(max(strings - 1, 1))
        let height = topPad + fretPitch * CGFloat(frets) + markerPad

        return Canvas { context, size in
            let left = sidePad
            let right = size.width - sidePad
            let top = topPad
            let gridBottom = top + fretPitch * CGFloat(frets)
            let stringSpacing = strings > 1 ? (right - left) / CGFloat(strings - 1) : 0

            if start == 1 {
                var nut = Path()
                nut.move(to: CGPoint(x: left, y: top))
                nut.addLine(to: CGPoint(x: right, y: top))
                context.stroke(nut, with: .color(.primary), lineWidth: 3)
            } else {
                let label = Text("\(start)fr")
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundColor(.secondary)
                context.draw(label, at: CGPoint(x: left - 12, y: top + fretPitch / 2), anchor: .center)
            }

            for f in 0...frets {
                let y = top + CGFloat(f) * fretPitch
                var path = Path()
                path.move(to: CGPoint(x: left, y: y))
                path.addLine(to: CGPoint(x: right, y: y))
                let width: CGFloat = (f == 0 && start == 1) ? 0 : 1
                if width > 0 {
                    context.stroke(path, with: .color(.secondary.opacity(0.7)), lineWidth: width)
                }
            }

            for s in 0..<strings {
                let x = left + CGFloat(s) * stringSpacing
                var path = Path()
                path.move(to: CGPoint(x: x, y: top))
                path.addLine(to: CGPoint(x: x, y: gridBottom))
                context.stroke(path, with: .color(.primary.opacity(0.85)), lineWidth: 1)

                guard s < fretValues.count else { continue }
                let value = fretValues[s]
                let markerY = gridBottom + 12

                if value == nil {
                    let muted = Text("×").font(.system(size: 12, weight: .bold))
                    context.draw(muted, at: CGPoint(x: x, y: markerY), anchor: .center)
                } else {
                    let circle = Path(ellipseIn: CGRect(x: x - 4.5, y: markerY - 4.5, width: 9, height: 9))
                    context.stroke(circle, with: .color(.primary), lineWidth: 1.2)
                }

                guard let fret = value, fret > 0 else { continue }
                let relative = fret - start + 1
                guard relative >= 1, relative <= frets else { continue }
                let y = top + (CGFloat(relative) - 0.5) * fretPitch
                let dotSize: CGFloat = 15
                let dot = Path(ellipseIn: CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize))
                context.fill(dot, with: .color(.white))
                let finger = max(1, min(fret - start + 1, 4))
                let number = Text("\(finger)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                context.draw(number, at: CGPoint(x: x, y: y), anchor: .center)
            }
        }
        .frame(width: width, height: height)
        .accessibilityLabel("Diagrama de \(title)")
    }
}
