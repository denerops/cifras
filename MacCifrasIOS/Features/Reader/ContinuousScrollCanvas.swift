import MacCifrasCore
import SwiftUI

/// Single-column vertical cifra. Lyric/chord lines wrap to the phone width;
/// tablature blocks shrink to fit and trim trailing empty fret space.
struct ContinuousScrollCanvas: View {
    let chunks: [RenderedChunk]
    let fontSize: Double
    let transposeSemitones: Int
    let instrument: InstrumentKind
    let song: SongDocument
    let contentWidth: CGFloat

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
                            instrument: instrument,
                            maxWidth: contentWidth
                        )
                    }
                }
                .id("scroll-line-\(index)")
            }
        }
        .font(.system(size: fontSize, design: .monospaced))
        .frame(width: contentWidth, alignment: .topLeading)
    }

    @ViewBuilder
    private func lineView(_ lineTokens: [CifraToken]) -> some View {
        if lineTokens.isEmpty {
            Text(" ")
                .foregroundStyle(.clear)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TokenFlowLayout(lineSpacing: PagePaginator.readerLineSpacing) {
                ForEach(Array(Self.flowPieces(from: lineTokens).enumerated()), id: \.offset) { _, piece in
                    switch piece {
                    case .character(let text):
                        Text(text)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    case .chord(let name):
                        ChordBadge(
                            model: ChordPresentation.resolve(
                                bodyName: name,
                                transposeSemitones: transposeSemitones,
                                song: song,
                                instrument: instrument
                            )
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private enum FlowPiece {
        case character(String)
        case chord(String)
    }

    /// Split lyric text into characters so long lines can wrap mid-phrase on narrow screens.
    private static func flowPieces(from tokens: [CifraToken]) -> [FlowPiece] {
        var pieces: [FlowPiece] = []
        for token in tokens {
            switch token.kind {
            case .text(let text), .tablatureText(let text):
                for character in text {
                    pieces.append(.character(String(character)))
                }
            case .chord(let name), .tablatureChord(let name):
                pieces.append(.chord(name))
            case .lineBreak:
                continue
            }
        }
        return pieces
    }
}

/// Wraps token views onto the next line when they exceed the available width.
private struct TokenFlowLayout: Layout {
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        guard !subviews.isEmpty else {
            return CGSize(width: maxWidth.isFinite ? maxWidth : 0, height: 0)
        }

        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if maxWidth.isFinite, x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width
            totalHeight = y + rowHeight
        }

        let width = maxWidth.isFinite ? maxWidth : x
        return CGSize(width: width, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.minX + maxWidth {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: x, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            x += size.width
            rowHeight = max(rowHeight, size.height)
        }
    }
}
