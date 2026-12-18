import SwiftUI

/// Music symbols from Bravura outlines. The system font has no clef, rest, or accidental.
enum PartituraSymbols {
    static func drawClef(
        _ clef: Clef,
        origin: CGPoint,
        space: CGFloat,
        in context: inout GraphicsContext
    ) {
        switch clef {
        case .treble:
            // The G clef's origin sits on the G line, one space above the bottom line.
            EngravedGlyphs.draw(
                .gClef,
                origin: CGPoint(x: origin.x, y: origin.y - space),
                space: space,
                in: &context
            )
        case .bass:
            // The F clef's origin sits on the F line, three spaces above the bottom line.
            EngravedGlyphs.draw(
                .fClef,
                origin: CGPoint(x: origin.x, y: origin.y - space * 3),
                space: space,
                in: &context
            )
        }
    }

    static func drawAccidental(
        _ alter: Int,
        center: CGPoint,
        space: CGFloat,
        in context: inout GraphicsContext
    ) {
        let glyph: EngravedGlyph
        if alter > 0 {
            glyph = .accidentalSharp
        } else if alter < 0 {
            glyph = .accidentalFlat
        } else {
            glyph = .accidentalNatural
        }
        let width = EngravedGlyphs.width(glyph) * space
        EngravedGlyphs.draw(
            glyph,
            origin: CGPoint(x: center.x - width / 2, y: center.y),
            space: space,
            in: &context
        )
    }

    static func drawRest(
        _ length: NoteLength,
        center: CGPoint,
        space: CGFloat,
        in context: inout GraphicsContext
    ) {
        let glyph: EngravedGlyph
        var origin = center
        if length.inQuarters >= 4 {
            glyph = .restWhole
            origin.y -= space
        } else if length.inQuarters >= 2 {
            glyph = .restHalf
        } else if length.inQuarters >= 1 {
            glyph = .restQuarter
        } else if length.inQuarters >= 0.5 {
            glyph = .rest8th
        } else if length.inQuarters >= 0.25 {
            glyph = .rest16th
        } else if length.inQuarters >= 0.125 {
            glyph = .rest32nd
        } else {
            glyph = .rest64th
        }
        origin.x -= EngravedGlyphs.width(glyph) * space / 2
        EngravedGlyphs.draw(glyph, origin: origin, space: space, in: &context)
    }

    static func drawNotehead(filled: Bool, whole: Bool, center: CGPoint, space: CGFloat, in context: inout GraphicsContext) {
        let glyph: EngravedGlyph = filled ? .noteheadBlack : (whole ? .noteheadWhole : .noteheadHalf)
        let width = EngravedGlyphs.width(glyph) * space
        EngravedGlyphs.draw(
            glyph,
            origin: CGPoint(x: center.x - width / 2, y: center.y),
            space: space,
            in: &context
        )
    }

    static func drawFlag(count: Int, tip: CGPoint, stemUp: Bool, space: CGFloat, in context: inout GraphicsContext) {
        let glyph: EngravedGlyph
        if stemUp {
            switch count {
            case 1: glyph = .flag8thUp
            case 2: glyph = .flag16thUp
            case 3: glyph = .flag32ndUp
            default: glyph = .flag64thUp
            }
        } else {
            switch count {
            case 1: glyph = .flag8thDown
            case 2: glyph = .flag16thDown
            case 3: glyph = .flag32ndDown
            default: glyph = .flag64thDown
            }
        }
        let stemWidth = max(1.15, space * 0.12)
        EngravedGlyphs.draw(
            glyph,
            origin: CGPoint(x: tip.x - stemWidth / 2, y: tip.y),
            space: space,
            in: &context
        )
    }
}
