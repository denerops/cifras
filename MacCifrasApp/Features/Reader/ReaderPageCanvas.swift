import SwiftUI
import MacCifrasCore

enum RenderedChunk: Equatable {
    case plain([CifraToken])
    case tablature([[CifraToken]])
}

struct RenderedColumn: Equatable {
    var chunks: [RenderedChunk]
}

struct RenderedPage: Equatable {
    var columns: [RenderedColumn]
}

/// Isolated page surface. `Equatable` skips body work when only the split-view width is animating.
struct ReaderPageCanvas: View, Equatable {
    let page: RenderedPage
    let fontSize: Double
    let transposeSemitones: Int
    let instrument: InstrumentKind
    let song: SongDocument

    nonisolated static func == (lhs: ReaderPageCanvas, rhs: ReaderPageCanvas) -> Bool {
        lhs.fontSize == rhs.fontSize
            && lhs.transposeSemitones == rhs.transposeSemitones
            && lhs.instrument == rhs.instrument
            && lhs.song.id == rhs.song.id
            && lhs.page == rhs.page
    }

    var body: some View {
        HStack(alignment: .top, spacing: 36) {
            ForEach(Array(page.columns.enumerated()), id: \.offset) { _, column in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(column.chunks.enumerated()), id: \.offset) { _, chunk in
                        switch chunk {
                        case .plain(let line):
                            lineView(line)
                        case .tablature(let tabLines):
                            TablatureBlockView(
                                lines: tabLines,
                                fontSize: fontSize,
                                displayName: { Transpose.chord($0, by: transposeSemitones) },
                                chord: { song.chord(named: $0) },
                                instrument: instrument
                            )
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .font(.system(size: fontSize, design: .monospaced))
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func lineView(_ lineTokens: [CifraToken]) -> some View {
        if lineTokens.isEmpty {
            Text(" ")
                .foregroundStyle(.clear)
                .fixedSize(horizontal: true, vertical: false)
        } else if let plain = Self.plainTextIfNoChords(lineTokens) {
            // One Text instead of N token views — big win on lyric-heavy pages.
            Text(plain)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                ForEach(Array(lineTokens.enumerated()), id: \.offset) { _, token in
                    tokenView(token)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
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
                displayName: Transpose.chord(name, by: transposeSemitones),
                chord: song.chord(named: name),
                instrument: instrument
            )
        case .lineBreak:
            EmptyView()
        }
    }

    private static func plainTextIfNoChords(_ line: [CifraToken]) -> String? {
        var text = ""
        for token in line {
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                text += value
            case .chord, .tablatureChord, .lineBreak:
                return nil
            }
        }
        return text
    }
}
