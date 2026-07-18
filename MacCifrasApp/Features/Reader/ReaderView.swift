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
        let allLines = lines(from: song.tokens)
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
        case .text(let text):
            Text(text)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        case .chord(let name):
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
}
