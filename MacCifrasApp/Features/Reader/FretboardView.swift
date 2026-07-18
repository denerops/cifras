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

    private var fretValues: [Int?] {
        // Cifra Club order is low E → high e for guitar (left to right in string).
        // We draw top string (high) at the top.
        let parsed: [Int?] = shape.frets.prefix(stringCount).map { token in
            let t = token.uppercased()
            if t == "X" { return nil }
            return Int(t)
        }
        // Pad if needed
        var values = parsed
        while values.count < stringCount { values.append(nil) }
        return Array(values.prefix(stringCount))
    }

    private var displayFrets: Int {
        let played = fretValues.compactMap { $0 }
        let maxFret = played.max() ?? 0
        if maxFret <= 4 { return 4 }
        return min(max(maxFret, 4), 7)
    }

    private var baseFret: Int {
        let played = fretValues.compactMap { $0 }.filter { $0 > 0 }
        guard let minFret = played.min(), minFret > 1, (played.max() ?? 0) > 4 else {
            return 1
        }
        return minFret
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(.primary)

            if shape.instrument == .keyboard || shape.frets.count > 6 && shape.instrument.stringCount == 0 {
                Text(shape.frets.joined(separator: " "))
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            } else {
                canvas
            }

            Text(shape.instrument.displayName)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(minWidth: 140)
    }

    private var canvas: some View {
        let strings = stringCount
        let frets = displayFrets
        let start = baseFret

        return Canvas { context, size in
            let left: CGFloat = 18
            let right: CGFloat = size.width - 10
            let top: CGFloat = 12
            let bottom: CGFloat = size.height - 10
            let stringSpacing = strings > 1 ? (bottom - top) / CGFloat(strings - 1) : 0
            let fretSpacing = (right - left) / CGFloat(frets)

            // Nut / base fret label
            if start == 1 {
                var nut = Path()
                nut.move(to: CGPoint(x: left, y: top - 2))
                nut.addLine(to: CGPoint(x: left, y: bottom + 2))
                context.stroke(nut, with: .color(.primary), lineWidth: 3)
            } else {
                let label = Text("\(start)").font(.system(size: 9, weight: .semibold))
                context.draw(label, at: CGPoint(x: left - 10, y: (top + bottom) / 2), anchor: .center)
            }

            // Frets
            for f in 0...frets {
                let x = left + CGFloat(f) * fretSpacing
                var path = Path()
                path.move(to: CGPoint(x: x, y: top))
                path.addLine(to: CGPoint(x: x, y: bottom))
                context.stroke(path, with: .color(.secondary.opacity(0.7)), lineWidth: 1)
            }

            // Strings (high to low visually: reverse)
            for s in 0..<strings {
                let y = top + CGFloat(s) * stringSpacing
                var path = Path()
                path.move(to: CGPoint(x: left, y: y))
                path.addLine(to: CGPoint(x: right, y: y))
                context.stroke(path, with: .color(.primary.opacity(0.85)), lineWidth: 1)

                let valueIndex = strings - 1 - s
                guard valueIndex < fretValues.count else { continue }
                let value = fretValues[valueIndex]

                if value == nil {
                    let muted = Text("×").font(.system(size: 11, weight: .bold))
                    context.draw(muted, at: CGPoint(x: left - 10, y: y), anchor: .center)
                } else if value == 0 {
                    let circle = Path(ellipseIn: CGRect(x: left - 15, y: y - 5, width: 10, height: 10))
                    context.stroke(circle, with: .color(.primary), lineWidth: 1.2)
                } else if let fret = value {
                    let relative = fret - start + 1
                    guard relative >= 1, relative <= frets else { continue }
                    let x = left + (CGFloat(relative) - 0.5) * fretSpacing
                    let dot = Path(ellipseIn: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
                    context.fill(dot, with: .color(Color.accentColor))
                }
            }
        }
        .frame(width: 150, height: CGFloat(max(strings, 4)) * 16 + 20)
    }
}
