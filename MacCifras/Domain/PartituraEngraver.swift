import CoreGraphics
import Foundation

/// One drawn mark. Coordinates grow right and down, in points.
public enum EngravedMark: Equatable, Sendable {
    case staffLine(CGRect)
    case barline(CGRect)
    case ledger(CGRect)
    case notehead(center: CGPoint, filled: Bool, width: CGFloat, height: CGFloat)
    case stem(CGRect)
    case beam(start: CGPoint, end: CGPoint, thickness: CGFloat)
    case dot(CGPoint)
    case measureNumber(Int, origin: CGPoint)
    case flag(count: Int, tip: CGPoint, stemUp: Bool)
    case accidental(alter: Int, center: CGPoint)
    case clef(Clef, origin: CGPoint, space: CGFloat)
    case fifths(Int, origin: CGPoint, space: CGFloat, clef: Clef)
    case time(TimeSignature, origin: CGPoint, space: CGFloat)
    case rest(NoteLength, center: CGPoint, space: CGFloat)
}

public struct EngravedPartitura: Equatable, Sendable {
    public var size: CGSize
    public var marks: [EngravedMark]

    public init(size: CGSize, marks: [EngravedMark]) {
        self.size = size
        self.marks = marks
    }
}

/// Lays a partitura out into staff systems. Duration spacing, not a picture of a file.
public enum PartituraEngraver {
    public static func engrave(
        _ partitura: Partitura,
        width: CGFloat,
        staffSpace: CGFloat = 10
    ) -> EngravedPartitura {
        let space = max(6, staffSpace)
        var marks: [EngravedMark] = []
        var y: CGFloat = space * 5.5
        for part in partitura.parts {
            for staff in part.staves {
                let engraved = engrave(staff: staff, width: width, staffSpace: space, top: y)
                marks.append(contentsOf: engraved.marks)
                y += engraved.height + space * 2
            }
        }
        let height = max(y, space * 8)
        return EngravedPartitura(size: CGSize(width: max(width, 1), height: height), marks: marks)
    }

    private struct SystemDraft {
        var measures: [MeasureDraft]
        var height: CGFloat
    }

    private struct MeasureDraft {
        var number: Int
        /// Width of the notes, without clef, key or time.
        var notesWidth: CGFloat
        var fifths: Int
        var showsFifths: Bool
        var time: TimeSignature?
        var events: [EventDraft]
    }

    private struct EventDraft {
        var localX: CGFloat
        var pitches: [SpelledPitch]
        var length: NoteLength
        var beamGroup: Int?
        /// Parallel to `pitches`. Nil keeps the accidental already in force.
        var accidentals: [Int?]
    }

    private static func engrave(
        staff: PartituraStaff,
        width: CGFloat,
        staffSpace: CGFloat,
        top: CGFloat
    ) -> (marks: [EngravedMark], height: CGFloat) {
        let measures = drafts(of: staff, space: staffSpace)
        let systems = pack(measures, width: width, space: staffSpace, clef: staff.clef)
        var marks: [EngravedMark] = []
        var cursorY = top
        let systemHeight = staffSpace * 16
        for (index, system) in systems.enumerated() {
            marks.append(contentsOf: draw(
                system: system,
                clef: staff.clef,
                width: width,
                space: staffSpace,
                top: cursorY,
                isLast: index == systems.count - 1
            ))
            cursorY += systemHeight
        }
        let height = CGFloat(max(systems.count, 1)) * systemHeight
        return (marks, height)
    }

    private static func drafts(of staff: PartituraStaff, space: CGFloat) -> [MeasureDraft] {
        var runningFifths = 0
        var runningTime = TimeSignature.common
        return staff.measures.enumerated().map { number, measure in
            let showsFifths = measure.fifths != nil
            if let fifths = measure.fifths { runningFifths = fifths }
            if let time = measure.time { runningTime = time }
            var shown: [Int: Int] = [:]
            var localX = space * 0.55
            var onset = 0.0
            var events: [EventDraft] = []
            var beamGroup: [Int] = []
            var beamBeat: Int?
            var nextBeam = 0

            func closeBeam() {
                defer {
                    beamGroup.removeAll()
                    beamBeat = nil
                }
                guard beamGroup.count >= 2 else { return }
                let id = nextBeam
                nextBeam += 1
                for index in beamGroup {
                    events[index].beamGroup = id
                }
            }

            for event in measure.events {
                let beat = runningTime.beatInQuarters
                let beatIndex = Int((onset + 0.0001) / beat)
                let nextOnset = onset + event.length.inQuarters
                let endsInsideBeat = nextOnset <= Double(beatIndex + 1) * beat + 0.0001
                let canBeam = event.length.flagCount > 0 && !event.isRest
                if !canBeam || !endsInsideBeat || (beamBeat != nil && beamBeat != beatIndex) {
                    closeBeam()
                }

                var accidentals: [Int?] = []
                for pitch in event.pitches {
                    let signature = SpelledPitch.signatureAlter(step: pitch.step.rawValue, fifths: runningFifths)
                    let previous = shown[pitch.diatonic]
                    let written = previous ?? signature
                    accidentals.append(pitch.alter == written ? nil : pitch.alter)
                    shown[pitch.diatonic] = pitch.alter
                }

                let accidentalCount = accidentals.compactMap { $0 }.count
                if accidentalCount > 0 {
                    localX += space * (0.85 + 0.45 * CGFloat(min(accidentalCount, 3) - 1))
                }
                let index = events.count
                events.append(EventDraft(
                    localX: localX,
                    pitches: event.pitches,
                    length: event.length,
                    beamGroup: nil,
                    accidentals: accidentals
                ))
                if canBeam, endsInsideBeat {
                    beamGroup.append(index)
                    beamBeat = beatIndex
                }
                localX += advance(for: event.length, space: space)
                onset = nextOnset
            }
            closeBeam()
            return MeasureDraft(
                number: number + 1,
                notesWidth: localX + space * 0.35,
                fifths: runningFifths,
                showsFifths: showsFifths,
                time: measure.time,
                events: events
            )
        }
    }

    private static func pack(
        _ measures: [MeasureDraft],
        width: CGFloat,
        space: CGFloat,
        clef: Clef
    ) -> [SystemDraft] {
        let left = leftInset(space) + clefColumn(clef, space: space)
        var systems: [SystemDraft] = []
        var current: [MeasureDraft] = []
        var used = left
        for measure in measures {
            let needed = laidWidth(measure, leading: current.isEmpty, space: space)
            if !current.isEmpty, used + needed > width - rightInset(space) {
                systems.append(SystemDraft(measures: current, height: space * 16))
                current = []
                used = left
            }
            let widthHere = laidWidth(measure, leading: current.isEmpty, space: space)
            current.append(measure)
            used += widthHere
        }
        if !current.isEmpty {
            systems.append(SystemDraft(measures: current, height: space * 16))
        }
        return systems
    }

    private static func leftInset(_ space: CGFloat) -> CGFloat { space * 0.35 }

    private static func rightInset(_ space: CGFloat) -> CGFloat { space * 0.55 }

    private static func clefColumn(_ clef: Clef, space: CGFloat) -> CGFloat {
        clef == .treble ? space * 3.7 : space * 3.5
    }

    /// Notes plus the key and time this measure prints.
    private static func laidWidth(_ measure: MeasureDraft, leading: Bool, space: CGFloat) -> CGFloat {
        measure.notesWidth + prefixWidth(measure, leading: leading, space: space)
    }

    private static func prefixWidth(_ measure: MeasureDraft, leading: Bool, space: CGFloat) -> CGFloat {
        var width: CGFloat = 0
        if leading || measure.showsFifths {
            width += CGFloat(min(abs(measure.fifths), 7)) * space * 1.05
        }
        if measure.time != nil {
            width += space * 2.05
        }
        return width
    }

    private static func draw(
        system: SystemDraft,
        clef: Clef,
        width: CGFloat,
        space: CGFloat,
        top: CGFloat,
        isLast: Bool
    ) -> [EngravedMark] {
        let bottom = top + space * 4
        let clefWidth = clefColumn(clef, space: space)
        let left = leftInset(space)
        let prefixSum = system.measures.enumerated().reduce(CGFloat(0)) { sum, item in
            sum + prefixWidth(item.element, leading: item.offset == 0, space: space)
        }
        let notesSum = system.measures.reduce(CGFloat(0)) { $0 + $1.notesWidth }
        let room = width - rightInset(space) - left - clefWidth - prefixSum
        let justify = !isLast || (notesSum > 1 && room < notesSum * 1.35)
        let scale = justify && notesSum > 1 && room > notesSum ? room / notesSum : 1
        let contentRight = left + clefWidth + prefixSum + notesSum * scale

        var marks: [EngravedMark] = []
        let finalHang: CGFloat = isLast ? space * 0.28 + max(space * 0.28, 2.4) : 0
        let staffWidth = max(contentRight - left + finalHang, space)
        for index in 0..<5 {
            let y = bottom - CGFloat(index) * space
            marks.append(.staffLine(CGRect(x: left, y: y, width: staffWidth, height: 1)))
        }

        if let number = system.measures.first?.number, number > 1 {
            marks.append(.measureNumber(number, origin: CGPoint(x: left, y: top - space * 1.55)))
        }

        var x = left + space * 0.15
        marks.append(.clef(clef, origin: CGPoint(x: x, y: bottom), space: space))
        x = left + clefWidth

        for (index, measure) in system.measures.enumerated() {
            let directions = groupDirections(measure.events, clef: clef)
            let leading = index == 0
            if leading || measure.showsFifths {
                marks.append(.fifths(measure.fifths, origin: CGPoint(x: x, y: bottom), space: space, clef: clef))
                x += CGFloat(min(abs(measure.fifths), 7)) * space * 1.05
            }
            if let time = measure.time {
                marks.append(.time(time, origin: CGPoint(x: x, y: bottom - space * 2), space: space))
                x += space * 2.05
            }

            var placed: [PlacedEvent] = []
            for event in measure.events {
                let centerX = x + event.localX * scale
                if event.pitches.isEmpty {
                    flushBeams(placed, space: space, into: &marks)
                    placed.removeAll()
                    marks.append(.rest(event.length, center: CGPoint(x: centerX, y: bottom - space * 2), space: space))
                } else {
                    let note = placeNotes(
                        event: event,
                        centerX: centerX,
                        clef: clef,
                        bottom: bottom,
                        space: space,
                        stemUp: event.beamGroup.flatMap { directions[$0] }
                    )
                    if let previous = placed.last?.beamGroup, previous != note.beamGroup {
                        flushBeams(placed, space: space, into: &marks)
                        placed.removeAll()
                    }
                    marks.append(contentsOf: note.marks)
                    placed.append(note)
                    if note.beamGroup == nil {
                        flushBeams(placed, space: space, into: &marks)
                        placed.removeAll()
                    }
                }
            }
            flushBeams(placed, space: space, into: &marks)

            x += measure.notesWidth * scale
            let isFinal = isLast && index == system.measures.count - 1
            marks.append(contentsOf: barline(at: x, bottom: bottom, space: space, final: isFinal))
        }
        return marks
    }

    private static func barline(at x: CGFloat, bottom: CGFloat, space: CGFloat, final: Bool) -> [EngravedMark] {
        let y = bottom - space * 4
        let height = space * 4
        let thin = max(1, space * 0.08)
        if final {
            return [
                .barline(CGRect(x: x, y: y, width: thin, height: height)),
                .barline(CGRect(x: x + space * 0.28, y: y, width: max(space * 0.28, 2.4), height: height))
            ]
        }
        return [.barline(CGRect(x: x, y: y, width: thin, height: height))]
    }

    private struct PlacedEvent {
        var marks: [EngravedMark]
        var beamGroup: Int?
        var stemUp: Bool
        var stemX: CGFloat
        var innerHeadY: CGFloat
        var outerHeadY: CGFloat
        var desiredTipY: CGFloat
        var flagCount: Int
        var hasStem: Bool
    }

    private static func groupDirections(_ events: [EventDraft], clef: Clef) -> [Int: Bool] {
        var buckets: [Int: [Int]] = [:]
        for event in events {
            guard let group = event.beamGroup else { continue }
            let relatives = event.pitches.map { $0.diatonic - clef.bottomLineDiatonic }
            buckets[group, default: []].append(contentsOf: relatives)
        }
        var result: [Int: Bool] = [:]
        for (group, relatives) in buckets {
            let average = Double(relatives.reduce(0, +)) / Double(max(relatives.count, 1))
            result[group] = average < 4
        }
        return result
    }

    private static func placeNotes(
        event: EventDraft,
        centerX: CGFloat,
        clef: Clef,
        bottom: CGFloat,
        space: CGFloat,
        stemUp forcedStem: Bool?
    ) -> PlacedEvent {
        let step = space / 2
        let positions = event.pitches.map { pitch -> (y: CGFloat, relative: Int) in
            let relative = pitch.diatonic - clef.bottomLineDiatonic
            let y = bottom - CGFloat(relative) * step
            return (y, relative)
        }
        let highest = positions.map(\.relative).max() ?? 0
        let stemUp = forcedStem ?? (highest < 4)
        let headSpaces: CGFloat = event.length.isFilled || event.length.hasStem ? 1.18 : 1.688
        let headWidth = space * headSpaces
        let headHeight = space
        let shift = secondShifts(positions.map(\.relative), stemUp: stemUp, headWidth: headWidth)
        var marks: [EngravedMark] = []
        var heads: [(x: CGFloat, y: CGFloat, relative: Int)] = []

        for (offset, position) in positions.enumerated() {
            let x = centerX + (shift[offset] ?? 0)
            heads.append((x, position.y, position.relative))
            marks.append(.notehead(
                center: CGPoint(x: x, y: position.y),
                filled: event.length.isFilled,
                width: headWidth,
                height: headHeight
            ))
            marks.append(contentsOf: ledgers(
                relative: position.relative,
                centerX: x,
                bottom: bottom,
                space: space,
                headWidth: headWidth
            ))
        }

        let leftEdge = heads.map(\.x).min() ?? centerX
        marks.append(contentsOf: accidentals(
            event.accidentals,
            positions: positions,
            leftEdge: leftEdge - headWidth / 2,
            space: space
        ))

        if event.length.dotCount > 0 {
            let rightEdge = (heads.map(\.x).max() ?? centerX) + headWidth / 2
            for (dotIndex, head) in heads.enumerated() {
                let onLine = head.relative.isMultiple(of: 2)
                let dotY = onLine ? head.y - step * 0.5 : head.y
                for copy in 0..<event.length.dotCount {
                    let x = rightEdge + space * (0.42 + CGFloat(copy) * 0.48) + CGFloat(dotIndex) * 0
                    marks.append(.dot(CGPoint(x: x, y: dotY)))
                }
            }
        }

        let stemThickness = max(1.15, space * 0.12)
        let rightX = heads.map(\.x).max() ?? centerX
        let leftX = heads.map(\.x).min() ?? centerX
        let stemXUp = rightX - headWidth / 2 + space * 1.18 - stemThickness / 2
        let stemXDown = leftX - headWidth / 2 + stemThickness / 2
        let lowest = heads.map(\.y).max() ?? bottom
        let highestY = heads.map(\.y).min() ?? bottom
        let attach = space * 0.168
        let inner = stemUp ? lowest - attach : highestY + attach
        let outer = stemUp ? highestY : lowest
        let reach = space * 3.4
        return PlacedEvent(
            marks: marks,
            beamGroup: event.beamGroup,
            stemUp: stemUp,
            stemX: stemUp ? stemXUp : stemXDown,
            innerHeadY: inner,
            outerHeadY: outer,
            desiredTipY: outer + (stemUp ? -reach : reach),
            flagCount: event.length.flagCount,
            hasStem: event.length.hasStem
        )
    }

    /// A second puts the inner note on the other side of the stem.
    private static func secondShifts(_ relatives: [Int], stemUp: Bool, headWidth: CGFloat) -> [Int: CGFloat] {
        let order = relatives.enumerated().sorted { lhs, rhs in
            stemUp ? lhs.element > rhs.element : lhs.element < rhs.element
        }
        var shifts: [Int: CGFloat] = [:]
        var column = 0
        var previous: Int?
        let side: CGFloat = stemUp ? headWidth * 0.95 : -headWidth * 0.95
        for item in order {
            if let previous, abs(item.element - previous) <= 1 {
                column = 1 - column
            } else {
                column = 0
            }
            if column == 1 {
                shifts[item.offset] = side
            }
            previous = item.element
        }
        return shifts
    }

    private static func accidentals(
        _ alters: [Int?],
        positions: [(y: CGFloat, relative: Int)],
        leftEdge: CGFloat,
        space: CGFloat
    ) -> [EngravedMark] {
        var pending: [(alter: Int, y: CGFloat)] = []
        for (offset, alter) in alters.enumerated() where offset < positions.count {
            if let alter {
                pending.append((alter, positions[offset].y))
            }
        }
        pending.sort { $0.y < $1.y }
        var columnYs: [[CGFloat]] = []
        var placed: [(alter: Int, y: CGFloat, column: Int)] = []
        for item in pending {
            if let index = columnYs.firstIndex(where: { column in
                column.allSatisfy { abs($0 - item.y) >= space * 1.15 }
            }) {
                columnYs[index].append(item.y)
                placed.append((item.alter, item.y, index))
            } else {
                columnYs.append([item.y])
                placed.append((item.alter, item.y, columnYs.count - 1))
            }
        }
        return placed.map { item in
            .accidental(
                alter: item.alter,
                center: CGPoint(
                    x: leftEdge - space * 0.72 - CGFloat(item.column) * space * 0.78,
                    y: item.y
                )
            )
        }
    }

    private static func flushBeams(
        _ events: [PlacedEvent],
        space: CGFloat,
        into marks: inout [EngravedMark]
    ) {
        let beamed = events.filter { $0.beamGroup != nil && $0.hasStem }
        if beamed.count >= 2 {
            marks.append(contentsOf: beams(for: beamed, space: space))
            for event in beamed {
                guard let end = beamTip(event, in: beamed, space: space) else { continue }
                marks.append(stem(event, to: end, space: space))
            }
        }
        for event in events where event.beamGroup == nil && event.hasStem {
            marks.append(stem(event, to: event.desiredTipY, space: space))
            if event.flagCount > 0 {
                marks.append(.flag(
                    count: event.flagCount,
                    tip: CGPoint(x: event.stemX, y: event.desiredTipY),
                    stemUp: event.stemUp
                ))
            }
        }
    }

    private static func stem(_ event: PlacedEvent, to tipY: CGFloat, space: CGFloat) -> EngravedMark {
        let width = max(1.15, space * 0.12)
        return .stem(CGRect(
            x: event.stemX - width / 2,
            y: min(event.innerHeadY, tipY),
            width: width,
            height: max(abs(tipY - event.innerHeadY), 1)
        ))
    }

    private static func beams(for events: [PlacedEvent], space: CGFloat) -> [EngravedMark] {
        guard let first = events.first, let last = events.last, first.stemX != last.stemX else { return [] }
        let stemUp = first.stemUp
        let thickness = max(space * 0.5, 2.2)
        let span = last.stemX - first.stemX
        let raw = (last.desiredTipY - first.desiredTipY) / span
        let slope = min(max(raw, -0.3), 0.3)
        func lineY(_ x: CGFloat) -> CGFloat {
            first.desiredTipY + slope * (x - first.stemX)
        }
        var outward: CGFloat = 0
        for event in events {
            let y = lineY(event.stemX)
            if stemUp {
                let limit = event.outerHeadY - space * 2.5
                if y > limit { outward = max(outward, y - limit) }
            } else {
                let limit = event.outerHeadY + space * 2.5
                if y < limit { outward = max(outward, limit - y) }
            }
        }
        func beamY(_ x: CGFloat) -> CGFloat {
            lineY(x) + (stemUp ? -outward : outward)
        }
        var marks: [EngravedMark] = [
            .beam(
                start: CGPoint(x: first.stemX, y: beamY(first.stemX)),
                end: CGPoint(x: last.stemX, y: beamY(last.stemX)),
                thickness: stemUp ? thickness : -thickness
            )
        ]
        let maxFlags = events.map(\.flagCount).max() ?? 1
        if maxFlags >= 2 {
            let hang = (stemUp ? 1 : -1) * (thickness + space * 0.22)
            var segment: [PlacedEvent] = []
            func close() {
                guard segment.count >= 2, let start = segment.first, let end = segment.last else {
                    segment.removeAll()
                    return
                }
                marks.append(.beam(
                    start: CGPoint(x: start.stemX, y: beamY(start.stemX) + hang),
                    end: CGPoint(x: end.stemX, y: beamY(end.stemX) + hang),
                    thickness: stemUp ? thickness * 0.9 : -thickness * 0.9
                ))
                segment.removeAll()
            }
            for event in events {
                if event.flagCount >= 2 {
                    segment.append(event)
                } else {
                    close()
                }
            }
            close()
        }
        return marks
    }

    private static func beamTip(_ event: PlacedEvent, in events: [PlacedEvent], space: CGFloat) -> CGFloat? {
        guard let first = events.first, let last = events.last, first.stemX != last.stemX else { return nil }
        let span = last.stemX - first.stemX
        let raw = (last.desiredTipY - first.desiredTipY) / span
        let slope = min(max(raw, -0.3), 0.3)
        let y = first.desiredTipY + slope * (event.stemX - first.stemX)
        var outward: CGFloat = 0
        for other in events {
            let otherY = first.desiredTipY + slope * (other.stemX - first.stemX)
            if first.stemUp {
                let limit = other.outerHeadY - space * 2.5
                if otherY > limit { outward = max(outward, otherY - limit) }
            } else {
                let limit = other.outerHeadY + space * 2.5
                if otherY < limit { outward = max(outward, limit - otherY) }
            }
        }
        return y + (first.stemUp ? -outward : outward)
    }

    private static func ledgers(
        relative: Int,
        centerX: CGFloat,
        bottom: CGFloat,
        space: CGFloat,
        headWidth: CGFloat
    ) -> [EngravedMark] {
        let step = space / 2
        let width = headWidth * 1.55
        var marks: [EngravedMark] = []
        if relative < 0 {
            var line = -2
            while line >= relative {
                let y = bottom - CGFloat(line) * step
                marks.append(.ledger(CGRect(x: centerX - width / 2, y: y, width: width, height: 1)))
                line -= 2
            }
        } else if relative > 8 {
            var line = 10
            while line <= relative {
                let y = bottom - CGFloat(line) * step
                marks.append(.ledger(CGRect(x: centerX - width / 2, y: y, width: width, height: 1)))
                line += 2
            }
        }
        return marks
    }

    private static func advance(for length: NoteLength, space: CGFloat) -> CGFloat {
        let quarters = max(min(length.inQuarters, 4), 0.25)
        return space * (2.15 + 1.85 * CGFloat(quarters.squareRoot()))
    }
}
