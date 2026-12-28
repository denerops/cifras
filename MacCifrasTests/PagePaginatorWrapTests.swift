import XCTest
@testable import MacCifrasCore

final class PagePaginatorWrapTests: XCTestCase {
    private func plainText(_ lines: [[CifraToken]]) -> [String] {
        lines.map { line in
            line.map { token -> String in
                switch token.kind {
                case .text(let value), .tablatureText(let value):
                    return value
                case .chord(let name), .tablatureChord(let name):
                    return name
                case .lineBreak:
                    return ""
                }
            }.joined()
        }
    }

    private func wrappedLines(_ tokens: [CifraToken], cols: Int) -> [[CifraToken]] {
        let pages = PagePaginator.paginate(
            tokens: tokens,
            options: PagePaginatorOptions(
                columnCount: 1,
                linesPerColumn: 10_000,
                hideTablature: false,
                maxLineColumns: cols
            )
        )
        let chunks = pages.first?.columns.first?.chunks ?? []
        return chunks.compactMap { chunk -> [CifraToken]? in
            if case .plain(let line) = chunk { return line }
            return nil
        }
    }

    func testPairedWrapInterleavesChordAndLyricChunks() {
        let tokens: [CifraToken] = [
            .init(kind: .text("      ")),
            .init(kind: .chord("A/E")),
            .init(kind: .text("       ")),
            .init(kind: .chord("Cm6/Eb")),
            .init(kind: .text("  ")),
            .init(kind: .chord("G/D")),
            .init(kind: .text("          ")),
            .init(kind: .chord("C#m7(5-)")),
            .init(kind: .text(" ")),
            .init(kind: .chord("F#7(13-)")),
            .init(kind: .lineBreak),
            .init(kind: .text("  É inútil chorar,    noites enveredar")),
            .init(kind: .lineBreak),
        ]

        let texts = plainText(wrappedLines(tokens, cols: 39))
        let lyricFirst = texts.firstIndex { $0.contains("É inútil chorar") } ?? -1
        let chordSecond = texts.firstIndex { $0.contains("C#m7(5-)") } ?? -1
        let lyricSecond = texts.firstIndex { $0.trimmingCharacters(in: .whitespaces) == "enveredar" } ?? -1

        XCTAssertTrue(lyricFirst >= 0 && chordSecond > lyricFirst && lyricSecond > chordSecond, "\(texts)")
        XCTAssertTrue(texts.allSatisfy { $0.count <= 39 + 8 }, "\(texts)")
    }

    func testChordsBeyondLyricEndStayInSameRowWhenWide() {
        let tokens: [CifraToken] = [
            .init(kind: .text("      ")),
            .init(kind: .chord("A/E")),
            .init(kind: .text("       ")),
            .init(kind: .chord("Cm6/Eb")),
            .init(kind: .text("  ")),
            .init(kind: .chord("G/D")),
            .init(kind: .text("          ")),
            .init(kind: .chord("C#m7(5-)")),
            .init(kind: .text(" ")),
            .init(kind: .chord("F#7(13-)")),
            .init(kind: .lineBreak),
            .init(kind: .text("  É inútil chorar,    noites enveredar")),
            .init(kind: .lineBreak),
        ]

        let texts = plainText(wrappedLines(tokens, cols: 90))
        XCTAssertEqual(texts.count, 2, "\(texts)")
        XCTAssertTrue(texts[0].contains("F#7(13-)"), "\(texts)")
        XCTAssertTrue(texts[1].contains("enveredar"), "\(texts)")
    }

    func testNoWrapWhenColumnsZero() {
        let tokens: [CifraToken] = [
            .init(kind: .text("       ")),
            .init(kind: .chord("G7M")),
            .init(kind: .text("                 ")),
            .init(kind: .chord("Bb°")),
            .init(kind: .lineBreak),
            .init(kind: .text("  Desencana meu amor, tudo seu é muita dor, vive")),
            .init(kind: .lineBreak),
        ]
        XCTAssertEqual(wrappedLines(tokens, cols: 0).count, 2)
    }

    func testChordOnlyGroupWrapsByTokens() {
        let tokens: [CifraToken] = [
            .init(kind: .text("[Intro] ")),
            .init(kind: .chord("G7M")),
            .init(kind: .text("  ")),
            .init(kind: .chord("G7M(9)")),
            .init(kind: .text("  ")),
            .init(kind: .chord("C7M(9)")),
            .init(kind: .lineBreak),
        ]
        let texts = plainText(wrappedLines(tokens, cols: 20))
        XCTAssertFalse(texts.isEmpty)
        XCTAssertTrue(texts.allSatisfy { $0.count <= 24 }, "\(texts)")
        XCTAssertTrue(texts.joined().contains("G7M(9)"))
    }

    func testPureLyricWrapBreaksAtSpaces() {
        let tokens: [CifraToken] = [
            .init(kind: .text("Deixa o tempo resolver o que tem que acontecer livre!")),
            .init(kind: .lineBreak),
        ]
        let texts = plainText(wrappedLines(tokens, cols: 24))
        XCTAssertGreaterThan(texts.count, 1)
        XCTAssertTrue(texts.allSatisfy { $0.count <= 24 }, "\(texts)")
        XCTAssertTrue(texts.joined().contains("acontecer"))
    }
}
