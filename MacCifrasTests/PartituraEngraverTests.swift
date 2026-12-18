import XCTest
@testable import MacCifrasCore

final class PartituraEngraverTests: XCTestCase {
    func testMiddleCSitsOneLedgerBelowTheTrebleStaff() {
        let engraved = engrave(pitch: SpelledPitch(step: .c, octave: 4), clef: .treble)
        let bottom = bottomStaffLine(engraved)
        let head = notehead(engraved)
        let ledgers = ledgerYs(engraved)

        XCTAssertEqual(ledgers, [bottom + 10])
        XCTAssertEqual(head.y, bottom + 10)
        XCTAssertLessThan(stem(engraved).minY, head.y)
    }

    func testE4SitsOnTheTrebleBottomLine() {
        let engraved = engrave(pitch: SpelledPitch(step: .e, octave: 4), clef: .treble)
        XCTAssertEqual(notehead(engraved).y, bottomStaffLine(engraved))
        XCTAssertTrue(ledgerYs(engraved).isEmpty)
    }

    func testB4IsTheMiddleLineAndStemsDown() {
        let engraved = engrave(pitch: SpelledPitch(step: .b, octave: 4), clef: .treble)
        let lines = staffLineYs(engraved).sorted()
        XCTAssertEqual(notehead(engraved).y, lines[2])
        XCTAssertGreaterThan(stem(engraved).maxY, notehead(engraved).y)
    }

    func testG2SitsOnTheBassBottomLine() {
        let engraved = engrave(pitch: SpelledPitch(step: .g, octave: 2), clef: .bass)
        XCTAssertEqual(notehead(engraved).y, bottomStaffLine(engraved))
        XCTAssertTrue(ledgerYs(engraved).isEmpty)
    }

    func testQuarterIsFilledAndWholeIsOpen() {
        let quarter = engrave(pitch: SpelledPitch(step: .e, octave: 4), length: .quarter)
        let whole = engrave(pitch: SpelledPitch(step: .e, octave: 4), length: .whole)
        XCTAssertTrue(noteheadFilled(quarter))
        XCTAssertFalse(noteheadFilled(whole))
        XCTAssertTrue(stems(whole).isEmpty)
    }

    func testWholeNoteMeasureIsWiderThanAQuarter() {
        let whole = endBarline(.whole)
        let quarter = endBarline(.quarter)
        XCTAssertGreaterThan(whole, quarter)
    }

    func testTwoEighthsShareOneBeam() {
        let engraved = engrave(events: [
            .note(SpelledPitch(step: .e, octave: 4), .eighth),
            .note(SpelledPitch(step: .g, octave: 4), .eighth)
        ])
        XCTAssertEqual(beams(engraved).count, 1)
        XCTAssertTrue(flags(engraved).isEmpty)
    }

    func testALoneEighthCarriesAFlag() {
        let engraved = engrave(pitch: SpelledPitch(step: .e, octave: 4), length: .eighth)
        XCTAssertTrue(beams(engraved).isEmpty)
        XCTAssertEqual(flags(engraved), [1])
    }

    func testFourEighthsBeamInTwoBeats() {
        let engraved = engrave(events: (0..<4).map { _ in
            PartituraEvent.note(SpelledPitch(step: .e, octave: 4), .eighth)
        })
        XCTAssertEqual(beams(engraved).count, 2)
    }

    func testSharpInCMajorIsDrawnAndCancelledByANatural() {
        let engraved = engrave(events: [
            .note(SpelledPitch(step: .f, alter: 1, octave: 4), .quarter),
            .note(SpelledPitch(step: .f, octave: 4), .quarter)
        ])
        XCTAssertEqual(accidentals(engraved), [1, 0])
    }

    func testTransposeUpTwoMovesCMajorToDMajor() {
        let moved = melody(fifths: 0, pitch: SpelledPitch(step: .c, octave: 4)).transposed(by: 2)
        let measure = moved.parts[0].staves[0].measures[0]
        XCTAssertEqual(measure.fifths, 2)
        XCTAssertEqual(measure.events[0].pitches, [SpelledPitch(step: .d, octave: 4)])
    }

    func testTransposeUpOnePrefersDFlat() {
        let moved = melody(fifths: 0, pitch: SpelledPitch(step: .c, octave: 4)).transposed(by: 1)
        let measure = moved.parts[0].staves[0].measures[0]
        XCTAssertEqual(measure.fifths, -5)
        XCTAssertEqual(measure.events[0].pitches, [SpelledPitch(step: .d, alter: -1, octave: 4)])
        XCTAssertTrue(accidentals(PartituraEngraver.engrave(moved, width: 400)).isEmpty)
    }

    func testTransposeDownOneMovesToBMajor() {
        let moved = melody(fifths: 0, pitch: SpelledPitch(step: .c, octave: 4)).transposed(by: -1)
        let measure = moved.parts[0].staves[0].measures[0]
        XCTAssertEqual(measure.fifths, 5)
        XCTAssertEqual(measure.events[0].pitches, [SpelledPitch(step: .b, octave: 3)])
    }

    func testNarrowWidthGivesEachMeasureItsOwnSystem() {
        let partitura = Partitura(title: "Dois", parts: [
            PartituraPart(id: "p", name: "Violão", staves: [
                PartituraStaff(clef: .treble, measures: [
                    PartituraMeasure(fifths: 0, time: .common, events: [
                        .note(SpelledPitch(step: .c, octave: 4), .quarter)
                    ]),
                    PartituraMeasure(events: [
                        .note(SpelledPitch(step: .d, octave: 4), .quarter)
                    ])
                ])
            ])
        ])
        let narrow = PartituraEngraver.engrave(partitura, width: 1)
        let wide = PartituraEngraver.engrave(partitura, width: 800)
        XCTAssertEqual(staffLineYs(narrow).count, 10)
        XCTAssertEqual(staffLineYs(wide).count, 5)
    }

    private func melody(fifths: Int, pitch: SpelledPitch) -> Partitura {
        Partitura(title: "Tom", parts: [
            PartituraPart(id: "p", name: "Canto", staves: [
                PartituraStaff(clef: .treble, measures: [
                    PartituraMeasure(fifths: fifths, time: .common, events: [
                        .note(pitch, .quarter)
                    ])
                ])
            ])
        ])
    }

    private func engrave(
        pitch: SpelledPitch,
        length: NoteLength = .quarter,
        clef: Clef = .treble
    ) -> EngravedPartitura {
        engrave(events: [.note(pitch, length)], clef: clef)
    }

    private func engrave(events: [PartituraEvent], clef: Clef = .treble) -> EngravedPartitura {
        let partitura = Partitura(title: "Prova", parts: [
            PartituraPart(id: "p", name: "Canto", staves: [
                PartituraStaff(clef: clef, measures: [
                    PartituraMeasure(fifths: 0, time: .common, events: events)
                ])
            ])
        ])
        return PartituraEngraver.engrave(partitura, width: 400, staffSpace: 10)
    }

    private func staffLineYs(_ engraved: EngravedPartitura) -> [CGFloat] {
        engraved.marks.compactMap { mark in
            if case let .staffLine(rect) = mark { return rect.minY }
            return nil
        }
    }

    private func bottomStaffLine(_ engraved: EngravedPartitura) -> CGFloat {
        staffLineYs(engraved).max() ?? -1
    }

    private func notehead(_ engraved: EngravedPartitura) -> CGPoint {
        for case let .notehead(center, _, _, _) in engraved.marks {
            return center
        }
        XCTFail("sem cabeça de nota")
        return .zero
    }

    private func noteheadFilled(_ engraved: EngravedPartitura) -> Bool {
        for case let .notehead(_, filled, _, _) in engraved.marks {
            return filled
        }
        return false
    }

    private func stem(_ engraved: EngravedPartitura) -> CGRect {
        stems(engraved)[0]
    }

    private func stems(_ engraved: EngravedPartitura) -> [CGRect] {
        engraved.marks.compactMap { mark in
            if case let .stem(rect) = mark { return rect }
            return nil
        }
    }

    private func ledgerYs(_ engraved: EngravedPartitura) -> [CGFloat] {
        engraved.marks.compactMap { mark in
            if case let .ledger(rect) = mark { return rect.minY }
            return nil
        }
    }

    func testDottedQuarterDrawsOneDot() {
        let engraved = engrave(
            pitch: SpelledPitch(step: .e, octave: 4),
            length: NoteLength(quarters: 3, divisor: 2)
        )
        let dots = engraved.marks.filter { mark in
            if case .dot = mark { return true }
            return false
        }
        XCTAssertEqual(dots.count, 1)
    }

    func testAFullSystemReachesTheRightMargin() {
        let measures = (0..<8).map { index in
            PartituraMeasure(
                fifths: index == 0 ? 0 : nil,
                time: index == 0 ? .common : nil,
                events: (0..<4).map { _ in
                    PartituraEvent.note(SpelledPitch(step: .e, octave: 4), .quarter)
                }
            )
        }
        let partitura = Partitura(title: "Linha", parts: [
            PartituraPart(id: "p", name: "Violão", staves: [
                PartituraStaff(clef: .treble, measures: measures)
            ])
        ])
        let engraved = PartituraEngraver.engrave(partitura, width: 520, staffSpace: 10)
        let lines = engraved.marks.compactMap { mark -> CGRect? in
            if case let .staffLine(rect) = mark { return rect }
            return nil
        }
        let clefs = engraved.marks.filter { mark in
            if case .clef = mark { return true }
            return false
        }
        XCTAssertGreaterThan(clefs.count, 1)
        let firstY = lines.map(\.minY).min() ?? 0
        let firstRight = lines.filter { abs($0.minY - firstY) < 0.5 }.map(\.maxX).max() ?? 0
        XCTAssertGreaterThan(firstRight, 490)
    }

    private func beams(_ engraved: EngravedPartitura) -> [CGRect] {
        engraved.marks.compactMap { mark in
            if case let .beam(start, end, thickness) = mark {
                return CGRect(x: start.x, y: start.y, width: end.x - start.x, height: thickness)
            }
            return nil
        }
    }

    private func flags(_ engraved: EngravedPartitura) -> [Int] {
        engraved.marks.compactMap { mark in
            if case let .flag(count, _, _) = mark { return count }
            return nil
        }
    }

    private func accidentals(_ engraved: EngravedPartitura) -> [Int] {
        engraved.marks.compactMap { mark in
            if case let .accidental(alter, _) = mark { return alter }
            return nil
        }
    }

    private func endBarline(_ length: NoteLength) -> CGFloat {
        let engraved = engrave(pitch: SpelledPitch(step: .e, octave: 4), length: length)
        return engraved.marks.compactMap { mark in
            if case let .barline(rect) = mark { return rect.minX }
            return nil
        }.max() ?? 0
    }
}
