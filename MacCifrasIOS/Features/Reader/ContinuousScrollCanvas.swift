import MacCifrasCore
import SwiftUI

/// Single-column vertical cifra. Lyric lines are one wrapping `Text`.
/// Lines that mix words and chords wrap on word boundaries.
struct ContinuousScrollCanvas: View, Equatable {
    let chunks: [RenderedChunk]
    let fontSize: Double
    let transposeSemitones: Int
    let instrument: InstrumentKind
    let song: SongDocument
    let contentWidth: CGFloat
    let simplifyChords: Bool

    nonisolated static func == (lhs: ContinuousScrollCanvas, rhs: ContinuousScrollCanvas) -> Bool {
        lhs.fontSize == rhs.fontSize
            && lhs.transposeSemitones == rhs.transposeSemitones
            && lhs.instrument == rhs.instrument
            && lhs.simplifyChords == rhs.simplifyChords
            && lhs.song.id == rhs.song.id
            && lhs.chunks == rhs.chunks
            && Int(lhs.contentWidth.rounded()) == Int(rhs.contentWidth.rounded())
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
        } else if let plain = Self.plainTextIfNoChords(lineTokens) {
            Text(plain)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            TokenFlowLayout(lineSpacing: PagePaginator.readerLineSpacing) {
                ForEach(Array(Self.flowPieces(from: lineTokens).enumerated()), id: \.offset) { _, piece in
                    switch piece {
                    case .text(let text):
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
        case text(String)
        case chord(String)
    }

    /// Words and space-runs, so a chord line keeps its spacing without a view per letter.
    private static func flowPieces(from tokens: [CifraToken]) -> [FlowPiece] {
        var pieces: [FlowPiece] = []
        for token in tokens {
            switch token.kind {
            case .text(let text), .tablatureText(let text):
                appendWrapPieces(text, to: &pieces)
            case .chord(let name), .tablatureChord(let name):
                pieces.append(.chord(name))
            case .lineBreak:
                continue
            }
        }
        return pieces
    }

    private static func appendWrapPieces(_ text: String, to pieces: inout [FlowPiece]) {
        var word = ""
        func flushWord() {
            guard !word.isEmpty else { return }
            var start = word.startIndex
            while start < word.endIndex {
                let end = word.index(start, offsetBy: 24, limitedBy: word.endIndex) ?? word.endIndex
                pieces.append(.text(String(word[start..<end])))
                start = end
            }
            word = ""
        }
        for character in text {
            if character.isWhitespace {
                flushWord()
                if case .text(let last) = pieces.last, last.allSatisfy(\.isWhitespace) {
                    pieces[pieces.count - 1] = .text(last + String(character))
                } else {
                    pieces.append(.text(String(character)))
                }
            } else {
                word.append(character)
            }
        }
        flushWord()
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
