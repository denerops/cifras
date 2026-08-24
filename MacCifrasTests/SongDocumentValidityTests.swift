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
                .init(kind: .chord("C")),
                .init(kind: .lineBreak),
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
        XCTAssertFalse(document.needsChordReparse)
        XCTAssertFalse(document.needsRefresh)
    }

    func testMissingChordMarkersNeedsRefresh() {
        let longText = String(repeating: "Em7 G D4 A7(4) ", count: 10)
        let document = SongDocument(
            id: "1",
            title: "T",
            artist: "A",
            key: "C",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/a/t/")!,
            tokens: [
                .init(kind: .text(longText)),
                .init(kind: .lineBreak),
                .init(kind: .text("lyrics here")),
                .init(kind: .lineBreak),
                .init(kind: .text("more lyrics")),
                .init(kind: .lineBreak),
            ],
            chords: []
        )
        XCTAssertTrue(document.needsChordReparse)
        XCTAssertTrue(document.needsRefresh)
    }

    func testReactServerRefTitleNeedsMetadataRefresh() {
        let document = SongDocument(
            id: "1",
            title: "$5:props:children:1:props:songData",
            artist: "Artista desconhecido",
            key: "C",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/tom-jobim/corcovado/")!,
            tokens: [
                .init(kind: .chord("Am6")),
                .init(kind: .lineBreak),
                .init(kind: .text("lyrics")),
                .init(kind: .lineBreak),
                .init(kind: .text("more")),
                .init(kind: .lineBreak),
            ],
            chords: []
        )
        XCTAssertTrue(document.needsMetadataRefresh)
        XCTAssertTrue(document.needsRefresh)
    }

    func testEmptyShapesWithChordTokensNeedsShapeReparse() {
        let document = SongDocument(
            id: "1",
            title: "Stop Crying Your Heart Out",
            artist: "Oasis",
            key: "Bm",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/oasis/stop-crying-your-heart-out/")!,
            tokens: [
                .init(kind: .chord("Bm")),
                .init(kind: .lineBreak),
                .init(kind: .text("Hold up")),
                .init(kind: .lineBreak),
                .init(kind: .text("Hold on")),
                .init(kind: .lineBreak),
            ],
            chords: [
                Chord(displayName: "Bm", shapeName: "Bm", shapes: []),
            ]
        )
        XCTAssertTrue(document.needsShapeReparse)
        XCTAssertTrue(document.needsRefresh)
    }
}
