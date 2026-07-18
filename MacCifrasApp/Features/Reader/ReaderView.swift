import SwiftUI
import MacCifrasCore

struct ReaderView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        Group {
            if let song = model.song {
                // Both axes: cifra lines must not wrap; scroll sideways if columns are wide.
                ScrollView([.horizontal, .vertical]) {
                    cifraBody(song)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y > 16
                } action: { _, isScrolled in
                    guard model.isReaderTitleHidden != isScrolled else { return }
                    withAnimation(.smooth(duration: 0.2)) {
                        model.isReaderTitleHidden = isScrolled
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Color.clear
            }
        }
    }

    private func cifraBody(_ song: SongDocument) -> some View {
        let allLines = visibleLines(from: song.tokens)
        let columns = splitColumns(allLines, count: model.columnCount)

        return HStack(alignment: .top, spacing: 36) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, columnLines in
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(columnLines.enumerated()), id: \.offset) { _, lineTokens in
                        lineView(lineTokens)
                    }
                }
                // Keep intrinsic width so monospace spacing stays intact.
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .font(.system(size: model.fontSize, design: .monospaced))
        .textSelection(.enabled)
    }

    private func lineView(_ lineTokens: [CifraToken]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if lineTokens.isEmpty {
                Text(" ")
                    .foregroundStyle(.clear)
            } else {
                ForEach(Array(lineTokens.enumerated()), id: \.offset) { _, token in
                    tokenView(token)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func tokenView(_ token: CifraToken) -> some View {
        switch token.kind {
        case .text(let text), .tablatureText(let text):
            Text(text)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        case .chord(let name), .tablatureChord(let name):
            ChordBadge(
                originalName: name,
                displayName: model.displayName(for: name),
                chord: model.chord(for: name),
                instrument: model.selectedInstrument
            )
        case .lineBreak:
            EmptyView()
        }
    }

    private func visibleLines(from tokens: [CifraToken]) -> [[CifraToken]] {
        let all = lines(from: tokens)
        guard model.hideTablature else { return all }

        var result: [[CifraToken]] = []
        var index = 0
        while index < all.count {
            let line = all[index]
            let isTab = line.contains(where: \.isTablature) || looksLikeLegacyTabLine(line)
            if isTab {
                // Drop a preceding chord-only line that sat above the tab (legacy cache).
                if let last = result.last, isChordOnlyLine(last) {
                    result.removeLast()
                }
                index += 1
                continue
            }
            if isTabDecorationLine(line) {
                index += 1
                continue
            }
            result.append(line)
            index += 1
        }
        return result
    }

    private func lines(from tokens: [CifraToken]) -> [[CifraToken]] {
        var result: [[CifraToken]] = [[]]
        for token in tokens {
            if case .lineBreak = token.kind {
                result.append([])
            } else {
                result[result.count - 1].append(token)
            }
        }
        return result
    }

    private func splitColumns(_ lines: [[CifraToken]], count: Int) -> [[[CifraToken]]] {
        let columnCount = max(1, min(count, 3))
        guard columnCount > 1, lines.count > 1 else { return [lines] }

        let total = lines.count
        let baseSize = total / columnCount
        let remainder = total % columnCount

        var columns: [[[CifraToken]]] = []
        var start = 0
        for index in 0..<columnCount {
            let extra = index < remainder ? 1 : 0
            let end = min(start + baseSize + extra, total)
            columns.append(Array(lines[start..<end]))
            start = end
        }
        return columns
    }

    private func lineText(_ line: [CifraToken]) -> String {
        line.compactMap { token -> String? in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                return value
            default:
                return nil
            }
        }.joined()
    }

    private func looksLikeLegacyTabLine(_ line: [CifraToken]) -> Bool {
        let text = lineText(line).trimmingCharacters(in: .whitespaces)
        return text.range(of: #"^[EADGBCe]\|"#, options: .regularExpression) != nil
    }

    private func isChordOnlyLine(_ line: [CifraToken]) -> Bool {
        guard !line.isEmpty else { return false }
        return line.allSatisfy { token in
            switch token.kind {
            case .chord, .tablatureChord:
                return true
            case .text(let value), .tablatureText(let value):
                return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .lineBreak:
                return true
            }
        }
    }

    private func isTabDecorationLine(_ line: [CifraToken]) -> Bool {
        let text = lineText(line).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            scalar == "↓" || scalar == "↑" || CharacterSet.whitespaces.contains(scalar)
        }
    }
}
