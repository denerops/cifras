import SwiftUI
import MacCifrasCore

/// Tablature in the same visual language as the cifra: monospaced, flat on the
/// canvas, frets in chord green — no glass card or wire chrome.
struct TablatureBlockView: View {
    let lines: [[CifraToken]]
    let fontSize: Double
    let transposeSemitones: Int
    let song: SongDocument
    let instrument: InstrumentKind

    var body: some View {
        VStack(alignment: .leading, spacing: PagePaginator.readerLineSpacing) {
            ForEach(Array(headerLines.enumerated()), id: \.offset) { _, line in
                if TabLineClassifier.isTabDecorationLine(line) {
                    decorationView(line)
                } else {
                    chordOrPlainLine(line)
                }
            }

            ForEach(Array(staffLines.enumerated()), id: \.offset) { _, line in
                staffLineView(Self.parseStaff(TabLineClassifier.lineText(line)))
            }

            ForEach(Array(trailingDecorations.enumerated()), id: \.offset) { _, line in
                decorationView(line)
            }
        }
        .font(.system(size: fontSize, design: .monospaced))
        .fixedSize(horizontal: true, vertical: false)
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
                            .foregroundStyle(.primary)
                    case .lineBreak:
                        EmptyView()
                    }
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func staffLineView(_ parsed: ParsedStaff) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if !parsed.label.isEmpty {
                Text(parsed.label)
                    .fontWeight(.semibold)
                    .foregroundStyle(AppTheme.chord.opacity(0.75))
                Text("|")
                    .foregroundStyle(Color.primary.opacity(0.35))
            }

            ForEach(Array(parsed.cells.enumerated()), id: \.offset) { _, cell in
                cellView(cell)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func cellView(_ cell: StaffCell) -> some View {
        switch cell {
        case .gap:
            Text("-")
                .foregroundStyle(Color.primary.opacity(0.28))
        case .bar:
            Text("|")
                .foregroundStyle(Color.primary.opacity(0.35))
        case .mark(let text, let kind):
            Text(text)
                .fontWeight(kind == .fret ? .semibold : .medium)
                .foregroundStyle(AppTheme.chord)
        }
    }

    private func decorationView(_ line: [CifraToken]) -> some View {
        Text(TabLineClassifier.lineText(line))
            .foregroundStyle(AppTheme.chord.opacity(0.55))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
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
}
