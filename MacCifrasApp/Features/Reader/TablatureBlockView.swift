import SwiftUI
import MacCifrasCore

/// Renders tablature as continuous string lines with frets/techniques sitting on the wire.
struct TablatureBlockView: View {
    let lines: [[CifraToken]]
    let fontSize: Double
    let displayName: (String) -> String
    let chord: (String) -> Chord?
    let instrument: InstrumentKind

    private var charWidth: CGFloat { fontSize * 0.62 }
    private var rowHeight: CGFloat { fontSize * 1.15 }
    private var stringThickness: CGFloat { max(1.0, fontSize * 0.07) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(headerLines.enumerated()), id: \.offset) { _, line in
                if isDecorationLine(line) {
                    decorationView(line)
                } else {
                    chordOrPlainLine(line)
                }
            }

            if !staffLines.isEmpty {
                VStack(alignment: .leading, spacing: max(2, fontSize * 0.12)) {
                    ForEach(Array(staffLines.enumerated()), id: \.offset) { _, line in
                        staffLineView(line)
                    }
                }
                .padding(.vertical, 4)
            }

            ForEach(Array(trailingDecorations.enumerated()), id: \.offset) { _, line in
                decorationView(line)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(AppTheme.mist.opacity(0.78))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(AppTheme.haze.opacity(0.95), lineWidth: 1)
                }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var headerLines: [[CifraToken]] {
        Array(lines.prefix(while: { !isStringStaffLine($0) }))
    }

    private var staffLines: [[CifraToken]] {
        lines.filter(isStringStaffLine)
    }

    private var trailingDecorations: [[CifraToken]] {
        guard let lastStaff = lines.lastIndex(where: isStringStaffLine) else { return [] }
        return Array(lines.suffix(from: lastStaff + 1)).filter(isDecorationLine)
    }

    @ViewBuilder
    private func chordOrPlainLine(_ line: [CifraToken]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if line.isEmpty {
                Text(" ")
                    .foregroundStyle(.clear)
            } else {
                ForEach(Array(line.enumerated()), id: \.offset) { _, token in
                    switch token.kind {
                    case .tablatureChord(let name), .chord(let name):
                        ChordBadge(
                            originalName: name,
                            displayName: displayName(name),
                            chord: chord(name),
                            instrument: instrument
                        )
                    case .tablatureText(let text), .text(let text):
                        Text(text)
                            .foregroundStyle(.secondary)
                    case .lineBreak:
                        EmptyView()
                    }
                }
            }
        }
        .font(.system(size: fontSize, design: .monospaced))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func staffLineView(_ line: [CifraToken]) -> some View {
        let parsed = Self.parseStaff(plainText(from: line))

        return HStack(spacing: 0) {
            Text(parsed.label.isEmpty ? " " : parsed.label)
                .font(.system(size: fontSize * 0.85, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.secondary.opacity(0.9))
                .frame(width: charWidth, alignment: .trailing)
                .padding(.trailing, 6)

            ZStack {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.20))
                    .frame(height: stringThickness)
                    .frame(maxWidth: .infinity)

                HStack(spacing: 0) {
                    ForEach(Array(parsed.cells.enumerated()), id: \.offset) { _, cell in
                        cellView(cell)
                    }
                }
            }
            .frame(height: rowHeight)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func cellView(_ cell: StaffCell) -> some View {
        switch cell {
        case .gap:
            Color.clear
                .frame(width: charWidth, height: rowHeight)
        case .bar:
            Rectangle()
                .fill(Color.secondary.opacity(0.40))
                .frame(width: 1.2, height: rowHeight * 0.72)
                .frame(width: charWidth, height: rowHeight)
        case .mark(let text, let kind):
            Text(text)
                .font(.system(
                    size: fontSize * (kind == .fret ? 0.92 : 0.82),
                    weight: kind == .fret ? .bold : .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(kind == .fret ? AppTheme.chord : AppTheme.accent.opacity(0.88))
                .padding(.horizontal, text.count > 1 ? 2 : 1)
                .background {
                    Capsule(style: .continuous)
                        .fill(AppTheme.mist)
                        .padding(.vertical, 1)
                }
                .frame(width: charWidth * CGFloat(max(text.count, 1)), height: rowHeight)
        }
    }

    private func decorationView(_ line: [CifraToken]) -> some View {
        Text(plainText(from: line))
            .font(.system(size: fontSize * 0.85, design: .monospaced))
            .foregroundStyle(AppTheme.accent.opacity(0.55))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func plainText(from line: [CifraToken]) -> String {
        line.compactMap { token -> String? in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                return value
            default:
                return nil
            }
        }.joined()
    }

    private func isStringStaffLine(_ line: [CifraToken]) -> Bool {
        let text = plainText(from: line).trimmingCharacters(in: .whitespaces)
        if text.range(of: #"^[EADGBCe]\|"#, options: .regularExpression) != nil {
            return true
        }
        guard line.contains(where: \.isTablature) else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("|") && (trimmed.contains("-") || trimmed.contains(where: \.isNumber))
    }

    private func isDecorationLine(_ line: [CifraToken]) -> Bool {
        let text = plainText(from: line).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            scalar == "↓" || scalar == "↑" || CharacterSet.whitespaces.contains(scalar)
        }
    }

    // MARK: - Parsing

    private enum MarkKind {
        case fret
        case technique
    }

    private enum StaffCell {
        case gap
        case bar
        case mark(String, MarkKind)
    }

    private struct ParsedStaff {
        var label: String
        var cells: [StaffCell]
    }

    private static func parseStaff(_ raw: String) -> ParsedStaff {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        var label = ""
        var body = trimmed

        if let pipe = trimmed.firstIndex(of: "|") {
            let prefix = trimmed[..<pipe].trimmingCharacters(in: .whitespaces)
            if prefix.count == 1, "EADGBCe".contains(prefix) {
                label = String(prefix)
                body = String(trimmed[pipe...])
            }
        }

        var cells: [StaffCell] = []
        var index = body.startIndex
        while index < body.endIndex {
            let character = body[index]

            if character == "|" {
                cells.append(.bar)
                index = body.index(after: index)
                continue
            }

            if character == "-" || character.isWhitespace {
                cells.append(.gap)
                index = body.index(after: index)
                continue
            }

            // Group frets + techniques into one sitting mark on the string (e.g. 2h3p2, 0h2, 12).
            var mark = String(character)
            var cursor = body.index(after: index)
            while cursor < body.endIndex {
                let next = body[cursor]
                if next == "-" || next == "|" || next.isWhitespace { break }
                mark.append(next)
                cursor = body.index(after: cursor)
            }

            let kind: MarkKind = mark.contains(where: \.isNumber) ? .fret : .technique
            cells.append(.mark(mark, kind))
            index = cursor
        }

        return ParsedStaff(label: label, cells: cells)
    }

    /// Fallback styling when a tab row isn't grouped into a block.
    static func styledStaff(_ raw: String) -> AttributedString {
        let parsed = parseStaff(raw)
        var result = AttributedString(parsed.label.isEmpty ? "" : "\(parsed.label)|")
        for cell in parsed.cells {
            switch cell {
            case .gap:
                var dash = AttributedString("-")
                dash.foregroundColor = Color.secondary.opacity(0.2)
                result.append(dash)
            case .bar:
                var bar = AttributedString("|")
                bar.foregroundColor = Color.secondary.opacity(0.35)
                result.append(bar)
            case .mark(let text, let kind):
                var run = AttributedString(text)
                run.foregroundColor = kind == .fret ? AppTheme.chord : AppTheme.accent.opacity(0.85)
                result.append(run)
            }
        }
        return result
    }
}
