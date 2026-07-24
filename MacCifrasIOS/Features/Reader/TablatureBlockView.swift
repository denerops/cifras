import MacCifrasCore
import SwiftUI

/// Renders tablature as continuous string lines with frets/techniques sitting on the wire.
/// Trims trailing empty fret space and scales down to fit `maxWidth`.
struct TablatureBlockView: View {
    let lines: [[CifraToken]]
    let fontSize: Double
    let transposeSemitones: Int
    let song: SongDocument
    let instrument: InstrumentKind
    var maxWidth: CGFloat = .infinity

    private var charWidth: CGFloat { fontSize * 0.62 }
    private var rowHeight: CGFloat { fontSize * 1.15 }
    private var stringThickness: CGFloat { max(1.0, fontSize * 0.07) }

    private var trimmedStaff: [ParsedStaff] {
        Self.trimStaff(staffLines.map { Self.parseStaff(TabLineClassifier.lineText($0)) })
    }

    var body: some View {
        FitWidthScale(maxWidth: maxWidth) {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(headerLines.enumerated()), id: \.offset) { _, line in
                    if TabLineClassifier.isTabDecorationLine(line) {
                        decorationView(line)
                    } else {
                        chordOrPlainLine(line)
                    }
                }

                if !trimmedStaff.isEmpty {
                    VStack(alignment: .leading, spacing: max(2, fontSize * 0.12)) {
                        ForEach(Array(trimmedStaff.enumerated()), id: \.offset) { _, parsed in
                            staffLineView(parsed)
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
            .glassEffect(.regular, in: .rect(cornerRadius: 14))
        }
    }

    private var headerLines: [[CifraToken]] {
        Array(lines.prefix(while: { !TabLineClassifier.isStringStaffLine($0) }))
    }

    private var staffLines: [[CifraToken]] {
        lines.filter(TabLineClassifier.isStringStaffLine)
    }

    private var trailingDecorations: [[CifraToken]] {
        guard let lastStaff = lines.lastIndex(where: TabLineClassifier.isStringStaffLine) else {
            return []
        }
        return Array(lines.suffix(from: lastStaff + 1)).filter(TabLineClassifier.isTabDecorationLine)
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
                            model: ChordPresentation.resolve(
                                bodyName: name,
                                transposeSemitones: transposeSemitones,
                                song: song,
                                instrument: instrument
                            )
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

    private func staffLineView(_ parsed: ParsedStaff) -> some View {
        HStack(spacing: 0) {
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
                        .fill(AppTheme.canvas.opacity(0.92))
                        .padding(.vertical, 1)
                }
                .frame(width: charWidth * CGFloat(max(text.count, 1)), height: rowHeight)
        }
    }

    private func decorationView(_ line: [CifraToken]) -> some View {
        Text(TabLineClassifier.lineText(line))
            .font(.system(size: fontSize * 0.85, design: .monospaced))
            .foregroundStyle(AppTheme.accent.opacity(0.55))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Parsing / trim

    private enum MarkKind {
        case fret
        case technique
    }

    private enum StaffCell {
        case gap
        case bar
        case mark(String, MarkKind)

        var isUseful: Bool {
            if case .mark = self { return true }
            return false
        }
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

    /// Cuts long trailing empty dashes after the last fret/technique across all strings.
    private static func trimStaff(_ parsed: [ParsedStaff]) -> [ParsedStaff] {
        guard !parsed.isEmpty else { return parsed }

        var lastUseful = -1
        for staff in parsed {
            for (index, cell) in staff.cells.enumerated() where cell.isUseful {
                lastUseful = max(lastUseful, index)
            }
        }

        guard lastUseful >= 0 else {
            return parsed.map { staff in
                var copy = staff
                copy.cells = Array(staff.cells.prefix(8))
                return copy
            }
        }

        // Keep the last mark plus a short tail of wire — not a long empty run.
        let endIndex = lastUseful + 2
        return parsed.map { staff in
            var copy = staff
            if copy.cells.count > endIndex + 1 {
                copy.cells = Array(copy.cells.prefix(endIndex + 1))
            }
            while copy.cells.count - 1 > lastUseful, let last = copy.cells.last {
                switch last {
                case .gap, .bar:
                    copy.cells.removeLast()
                case .mark:
                    return copy
                }
            }
            return copy
        }
    }
}

/// Lays out content at its natural size, then scales uniformly to fit `maxWidth`.
private struct FitWidthScale<Content: View>: View {
    let maxWidth: CGFloat
    @ViewBuilder let content: () -> Content

    @State private var naturalSize: CGSize = .zero

    private var scale: CGFloat {
        guard naturalSize.width > 1, maxWidth.isFinite, maxWidth > 1 else { return 1 }
        return min(1, maxWidth / naturalSize.width)
    }

    var body: some View {
        content()
            .fixedSize(horizontal: true, vertical: true)
            .background {
                GeometryReader { geo in
                    Color.clear.preference(key: FitSizeKey.self, value: geo.size)
                }
            }
            .onPreferenceChange(FitSizeKey.self) { size in
                guard size.width > 1, size.height > 1 else { return }
                if size != naturalSize {
                    naturalSize = size
                }
            }
            .scaleEffect(scale, anchor: .topLeading)
            .frame(
                width: naturalSize.width > 1 ? naturalSize.width * scale : nil,
                height: naturalSize.height > 1 ? naturalSize.height * scale : nil,
                alignment: .topLeading
            )
            .frame(maxWidth: maxWidth.isFinite ? maxWidth : nil, alignment: .leading)
    }
}

private struct FitSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}
