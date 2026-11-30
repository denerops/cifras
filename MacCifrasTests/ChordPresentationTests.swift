import XCTest
@testable import MacCifrasCore

final class ChordPresentationTests: XCTestCase {
    func testResolveTransposesDisplayNameAndKeepsOriginalLookup() {
        let chord = Chord(
            displayName: "C",
            shapeName: "C",
            shapes: []
        )
        let song = SongDocument(
            id: "1",
            title: "T",
            artist: "A",
            key: "C",
            capo: 0,
            tuning: "",
            sourceURL: URL(string: "https://www.cifraclub.com.br/a/t/")!,
            tokens: [],
            chords: [chord]
        )

        let model = ChordPresentation.resolve(
            bodyName: "C",
            transposeSemitones: 2,
            song: song,
            instrument: .guitar
        )

        XCTAssertEqual(model.displayName, "D")
        XCTAssertEqual(model.chord?.displayName, "C")
        XCTAssertEqual(model.instrument, .guitar)
    }

    func testShapesForInstrumentIgnoresOtherInstrumentsAndEmptyFrets() {
        let guitarOpen = ChordShape(instrumentType: 1, tuning: "default", frets: ["X", "3", "2", "0", "1", "0"])
        let guitarBarre = ChordShape(instrumentType: 1, tuning: "default", frets: ["8", "10", "10", "9", "8", "8"])
        let emptyGuitar = ChordShape(instrumentType: 1, tuning: "default", frets: [])
        let uke = ChordShape(instrumentType: 10, tuning: "default", frets: ["0", "0", "0", "3"])
        let chord = Chord(
            displayName: "C",
            shapeName: "C",
            shapes: [guitarOpen, emptyGuitar, uke, guitarBarre]
        )

        XCTAssertEqual(chord.shapes(for: .guitar).count, 2)
        XCTAssertEqual(chord.shape(for: .guitar, index: 0)?.frets, guitarOpen.frets)
        XCTAssertEqual(chord.shape(for: .guitar, index: 1)?.frets, guitarBarre.frets)
        XCTAssertEqual(chord.shape(for: .guitar, index: 2)?.frets, guitarOpen.frets)
        XCTAssertEqual(chord.shape(for: .guitar, index: -1)?.frets, guitarBarre.frets)
        XCTAssertEqual(chord.shapes(for: .ukulele).count, 1)
        XCTAssertEqual(Chord.wrappingShapeIndex(5, count: 3), 2)
        XCTAssertEqual(Chord.wrappingShapeIndex(-1, count: 3), 2)
    }

    func testShapeFallsBackWhenInstrumentHasNoShapes() {
        let uke = ChordShape(instrumentType: 10, tuning: "default", frets: ["0", "0", "0", "3"])
        let chord = Chord(displayName: "C", shapeName: "C", shapes: [uke])

        XCTAssertTrue(chord.shapes(for: .guitar).isEmpty)
        XCTAssertEqual(chord.shape(for: .guitar, index: 0)?.instrument, .ukulele)
        XCTAssertEqual(chord.preferredShape(for: .guitar)?.instrument, .ukulele)
    }

    @MainActor
    func testChordShapeSelectionIsSharedByShapeNameAndInstrument() {
        let selection = ChordShapeSelection()
        selection.cycle(shapeName: "C", instrument: .guitar, count: 3, delta: 1)
        selection.cycle(shapeName: "C", instrument: .guitar, count: 3, delta: 1)
        XCTAssertEqual(selection.index(shapeName: "C", instrument: .guitar), 2)
        XCTAssertEqual(selection.index(shapeName: "C", instrument: .ukulele), 0)

        selection.cycle(shapeName: "C", instrument: .guitar, count: 3, delta: 1)
        XCTAssertEqual(selection.index(shapeName: "C", instrument: .guitar), 0)
        selection.cycle(shapeName: "C", instrument: .guitar, count: 3, delta: -1)
        XCTAssertEqual(selection.index(shapeName: "C", instrument: .guitar), 2)

        selection.reset()
        XCTAssertEqual(selection.index(shapeName: "C", instrument: .guitar), 0)
    }

    func testNamesInAppearanceOrderKeepsFirstChordAndSkipsRepeatsAndTablature() {
        let tokens = [
            CifraToken(kind: .text("[Intro] ")),
            CifraToken(kind: .chord("Am")),
            CifraToken(kind: .text(" ")),
            CifraToken(kind: .chord("G")),
            CifraToken(kind: .lineBreak),
            CifraToken(kind: .chord("Am")),
            CifraToken(kind: .tablatureChord("F")),
            CifraToken(kind: .chord("C")),
            CifraToken(kind: .chord("G")),
            CifraToken(kind: .chord("")),
        ]

        XCTAssertEqual(
            ChordPresentation.namesInAppearanceOrder(tokens: tokens),
            ["Am", "G", "C"]
        )
    }

    func testDiagramRailUsesOneColumnWhenTheHeightFitsEveryCard() {
        let metrics = ChordDiagramRailLayout.metrics(
            itemCount: 3,
            viewportHeight: 400,
            maxRailWidth: 500,
            cardWidth: 100,
            cardHeight: 100,
            spacing: 0,
            horizontalInset: 0,
            verticalInset: 0,
            bottomInset: 0
        )

        XCTAssertEqual(metrics.columnCount, 1)
        XCTAssertEqual(metrics.scale, 1)
        XCTAssertEqual(metrics.railWidth, 100)
        XCTAssertEqual(ChordDiagramRailLayout.rows(itemCount: 3, columnCount: 1), [[0], [1], [2]])
    }

    func testDiagramRailAddsColumnsToFitTheHeightAndReadingOrder() {
        let metrics = ChordDiagramRailLayout.metrics(
            itemCount: 5,
            viewportHeight: 100,
            maxRailWidth: 500,
            cardWidth: 100,
            cardHeight: 100,
            spacing: 0,
            horizontalInset: 0,
            verticalInset: 0,
            bottomInset: 0
        )

        XCTAssertEqual(metrics.columnCount, 5)
        XCTAssertEqual(metrics.railWidth, 500)
        XCTAssertEqual(
            ChordDiagramRailLayout.rows(itemCount: 5, columnCount: 5),
            [[0, 1, 2, 3, 4]]
        )
    }

    func testDiagramRailStopsAddingColumnsAtTheWidthBudget() {
        let metrics = ChordDiagramRailLayout.metrics(
            itemCount: 5,
            viewportHeight: 100,
            maxRailWidth: 250,
            cardWidth: 100,
            cardHeight: 100,
            spacing: 0,
            horizontalInset: 0,
            verticalInset: 0,
            bottomInset: 0
        )

        XCTAssertEqual(metrics.columnCount, 2)
        XCTAssertEqual(metrics.railWidth, 200)
        XCTAssertEqual(
            ChordDiagramRailLayout.rows(itemCount: 5, columnCount: 2),
            [[0, 1], [2, 3], [4]]
        )
    }

    func testDiagramRailScalesDownWhenOneCardIsWiderThanTheBudget() {
        let metrics = ChordDiagramRailLayout.metrics(
            itemCount: 2,
            viewportHeight: 400,
            maxRailWidth: 120,
            cardWidth: 200,
            cardHeight: 100,
            spacing: 0,
            horizontalInset: 0,
            verticalInset: 0,
            bottomInset: 0,
            minimumScale: 0.5
        )

        XCTAssertEqual(metrics.columnCount, 1)
        XCTAssertEqual(metrics.scale, 0.6, accuracy: 0.001)
        XCTAssertEqual(metrics.cardWidth, 120, accuracy: 0.001)
        XCTAssertEqual(metrics.railWidth, 120, accuracy: 0.001)
    }
}
