import XCTest
@testable import MacCifrasCore

final class SongDocumentValidityTests: XCTestCase {
    func testBrokenLineBreaksNeedsRefresh() {
        let longText = String(repeating: "a", count: 100)
        let document = SongDocument(
            id: "1",
            title: "T",
            artist: "A",
            key: "C",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/a/t/")!,
            tokens: [.init(kind: .text(longText))],
            chords: []
        )
        XCTAssertTrue(document.hasBrokenLineBreaks)
        XCTAssertTrue(document.needsRefresh)
    }

    func testLegacyTabTextNeedsTablatureReparse() {
        let document = SongDocument(
            id: "1",
            title: "T",
            artist: "A",
            key: "C",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/a/t/")!,
            tokens: [
                .init(kind: .text("verse")),
                .init(kind: .lineBreak),
                .init(kind: .text("e|--0--|")),
                .init(kind: .lineBreak),
                .init(kind: .text("B|--0--|")),
                .init(kind: .lineBreak),
                .init(kind: .text("G|--0--|")),
                .init(kind: .lineBreak),
            ],
            chords: []
        )
        XCTAssertTrue(document.needsTablatureReparse)
        XCTAssertTrue(document.needsRefresh)
    }

    func testMarkedTablatureDoesNotNeedReparse() {
        let document = SongDocument(
            id: "1",
            title: "T",
            artist: "A",
            key: "C",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/a/t/")!,
            tokens: [
                .init(kind: .text("verse")),
                .init(kind: .lineBreak),
                .init(kind: .tablatureText("e|--0--|")),
                .init(kind: .lineBreak),
                .init(kind: .text("more")),
                .init(kind: .lineBreak),
                .init(kind: .text("lines")),
                .init(kind: .lineBreak),
            ],
            chords: []
        )
        XCTAssertFalse(document.needsTablatureReparse)
        XCTAssertFalse(document.needsRefresh)
    }
}
