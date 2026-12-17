import SwiftUI
import MacCifrasCore

/// Single-column vertical cifra used by continuous auto-scroll mode.
struct ContinuousScrollCanvas: View, Equatable {
    let chunks: [RenderedChunk]
    let fontSize: Double
    let transposeSemitones: Int
    let instrument: InstrumentKind
    let song: SongDocument
    let simplifyChords: Bool

    nonisolated static func == (lhs: ContinuousScrollCanvas, rhs: ContinuousScrollCanvas) -> Bool {
        lhs.fontSize == rhs.fontSize
            && lhs.transposeSemitones == rhs.transposeSemitones
            && lhs.instrument == rhs.instrument
            && lhs.simplifyChords == rhs.simplifyChords
            && lhs.song.id == rhs.song.id
            && lhs.chunks == rhs.chunks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PagePaginator.readerLineSpacing) {
            ForEach(Array(chunks.enumerated()), id: \.offset) { index, chunk in
                Group {
                    switch chunk {
                    case .plain(let line):
                        lineView(line)
                    case .tablature(let tabLines):
                        TablatureBlockView(
                            lines: tabLines,
                            fontSize: fontSize,
                            transposeSemitones: transposeSemitones,
                            song: song,
                            instrument: instrument
                        )
                    }
                }
                .id("scroll-line-\(index)")
            }
        }
        .font(.system(size: fontSize, design: .monospaced))
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func lineView(_ lineTokens: [CifraToken]) -> some View {
        if lineTokens.isEmpty {
            Text(" ")
                .foregroundStyle(.clear)
                .fixedSize(horizontal: true, vertical: false)
        } else if let plain = Self.plainTextIfNoChords(lineTokens) {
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
                model: ChordPresentation.resolve(
                    bodyName: name,
                    transposeSemitones: transposeSemitones,
                    song: song,
                    instrument: instrument
                )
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
