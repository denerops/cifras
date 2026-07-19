import XCTest
@testable import MacCifrasCore

final class PagePaginatorTests: XCTestCase {
    func testHideTablatureDropsTabBlockAndLeadingChordLine() {
        let tokens: [CifraToken] = [
            .init(kind: .chord("Em")),
            .init(kind: .lineBreak),
            .init(kind: .tablatureText("e|--0--|")),
            .init(kind: .lineBreak),
            .init(kind: .text("lyrics here")),
            .init(kind: .lineBreak),
        ]

        let lines = PagePaginator.visibleLines(from: tokens, hideTablature: true)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(TabLineClassifier.lineText(lines[0]), "lyrics here")
    }

    func testAtomicTabBlockDoesNotSplitAcrossColumns() {
        var tokens: [CifraToken] = [
            .init(kind: .text("verse")),
            .init(kind: .lineBreak),
        ]
        // Chord header + 4 staff lines — must stay atomic.
        tokens.append(.init(kind: .chord("G")))
        tokens.append(.init(kind: .lineBreak))
        for string in ["e|--0--|", "B|--0--|", "G|--0--|", "D|--0--|"] {
            tokens.append(.init(kind: .tablatureText(string)))
            tokens.append(.init(kind: .lineBreak))
        }

        let pages = PagePaginator.buildPages(
            lines: PagePaginator.visibleLines(from: tokens, hideTablature: false),
            columnCount: 2,
            linesPerColumn: 3
        )

        // Tab block is 5 lines (chord + 4 staff). With capacity 3, verse alone fills
        // first column; tab starts a new column as one chunk.
        XCTAssertFalse(pages.isEmpty)
        let allChunks = pages.flatMap(\.columns).flatMap(\.chunks)
        let tabChunks = allChunks.compactMap { chunk -> [[CifraToken]]? in
            if case .tablature(let lines) = chunk { return lines }
            return nil
        }
        XCTAssertEqual(tabChunks.count, 1)
        XCTAssertEqual(tabChunks[0].count, 5)
    }

    func testLegacyTabLineClassifiedAsTab() {
        let line = [CifraToken(kind: .text("e|--2--0--|"))]
        XCTAssertTrue(TabLineClassifier.isTabLine(line))
        XCTAssertTrue(TabLineClassifier.isStringStaffLine(line))
        XCTAssertTrue(TabLineClassifier.looksLikeLegacyTabText("e|--2--0--|"))
    }

    func testDecorationLine() {
        let line = [CifraToken(kind: .text("↓ ↑"))]
        XCTAssertTrue(TabLineClassifier.isTabDecorationLine(line))
        XCTAssertFalse(TabLineClassifier.isTabLine(line))
    }

    func testLyricsOnlyDropsChordsAndChordOnlyLines() {
        let tokens: [CifraToken] = [
            .init(kind: .chord("Em")),
            .init(kind: .chord("G")),
            .init(kind: .lineBreak),
            .init(kind: .text("hoje a noite")),
            .init(kind: .lineBreak),
            .init(kind: .chord("C")),
            .init(kind: .text(" não tem luar")),
            .init(kind: .lineBreak),
        ]
        let lines = PagePaginator.visibleLines(
            from: tokens,
            hideTablature: false,
            contentMode: .lyricsOnly
        )
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(TabLineClassifier.lineText(lines[0]), "hoje a noite")
        XCTAssertEqual(TabLineClassifier.lineText(lines[1]), " não tem luar")
        XCTAssertFalse(lines[1].contains(where: {
            if case .chord = $0.kind { return true }
            return false
        }))
    }

    func testChordsOnlyKeepsChordsDropsPureLyrics() {
        let tokens: [CifraToken] = [
            .init(kind: .chord("Em")),
            .init(kind: .lineBreak),
            .init(kind: .text("only lyrics")),
            .init(kind: .lineBreak),
            .init(kind: .chord("G")),
            .init(kind: .text(" with words")),
            .init(kind: .lineBreak),
        ]
        let lines = PagePaginator.visibleLines(
            from: tokens,
            hideTablature: false,
            contentMode: .chordsOnly
        )
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(TabLineClassifier.isChordOnlyLine(lines[0]))
        XCTAssertTrue(lines[1].contains(where: {
            if case .chord("G") = $0.kind { return true }
            return false
        }))
    }

    func testLinesPerColumnLeavesBottomSlack() {
        let fontSize = 15.0
        let height: CGFloat = 600
        let count = PagePaginator.linesPerColumn(height: height, fontSize: fontSize)

        let lineHeight = CGFloat(fontSize) * 1.25
        let spacing = PagePaginator.readerLineSpacing
        let chrome = PagePaginator.readerTopPadding + PagePaginator.readerBottomPadding
        let used = CGFloat(count) * lineHeight + CGFloat(max(count - 1, 0)) * spacing + chrome

        XCTAssertGreaterThan(count, 0)
        XCTAssertLessThanOrEqual(used, height)
    }
}
