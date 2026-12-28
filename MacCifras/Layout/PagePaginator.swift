import CoreGraphics
import Foundation

public struct PagePaginatorOptions: Equatable, Sendable {
    public var columnCount: Int
    public var linesPerColumn: Int
    public var hideTablature: Bool
    public var contentMode: ReaderContentMode
    /// When > 0, lines are paired-wrapped to this many columns before paging.
    public var maxLineColumns: Int
    public var transposeSemitones: Int

    public init(
        columnCount: Int,
        linesPerColumn: Int,
        hideTablature: Bool,
        contentMode: ReaderContentMode = .full,
        maxLineColumns: Int = 0,
        transposeSemitones: Int = 0
    ) {
        self.columnCount = columnCount
        self.linesPerColumn = linesPerColumn
        self.hideTablature = hideTablature
        self.contentMode = contentMode
        self.maxLineColumns = maxLineColumns
        self.transposeSemitones = transposeSemitones
    }
}

/// Packs cifra tokens into newspaper-style pages. Pure: no SwiftUI.
public enum PagePaginator {
    /// Keep in sync with `ReaderView` / `ReaderPageCanvas` padding and VStack spacing.
    public static let readerTopPadding: CGFloat = 12
    /// Leaves room for the Spotify mini player overlay at the bottom of the reader.
    public static let readerBottomPadding: CGFloat = 86
    public static let readerLineSpacing: CGFloat = 6

    private struct LineSegment {
        var lines: [[CifraToken]]
        var isAtomic: Bool

        var lineCount: Int { lines.count }
    }

    public static func paginate(
        tokens: [CifraToken],
        options: PagePaginatorOptions
    ) -> [RenderedPage] {
        var lines = visibleLines(
            from: tokens,
            hideTablature: options.hideTablature,
            contentMode: options.contentMode
        )
        if options.maxLineColumns > 0 {
            lines = PairedLineWrapper.wrap(
                lines: lines,
                maxColumns: options.maxLineColumns,
                transposeSemitones: options.transposeSemitones
            )
        }
        return buildPages(
            lines: lines,
            columnCount: options.columnCount,
            linesPerColumn: options.linesPerColumn
        )
    }

    public static func linesPerColumn(height: CGFloat, fontSize: Double) -> Int {
        let verticalChrome = readerTopPadding + readerBottomPadding
        // Slack absorbs monospaced Text metric variance so the last line isn't clipped.
        let available = max(height - verticalChrome - 8, 48)
        let lineHeight = CGFloat(fontSize) * 1.25
        // n * lineHeight + (n - 1) * spacing <= available
        let stride = lineHeight + readerLineSpacing
        return max(1, Int(floor((available + readerLineSpacing) / stride)))
    }

    /// Newspaper flow into the requested columns. Chunks tablature blocks while packing.
    public static func buildPages(
        lines: [[CifraToken]],
        columnCount: Int,
        linesPerColumn: Int
    ) -> [RenderedPage] {
        let maxColumns = max(1, min(columnCount, 3))
        let capacity = max(1, linesPerColumn)
        let compacted = collapseBlankLines(lines)
        guard !compacted.isEmpty else { return [RenderedPage(columns: [])] }

        let segments = makeSegments(from: compacted)
        var pages: [RenderedPage] = []
        var pageColumns: [RenderedColumn] = []
        var column: [[CifraToken]] = []
        var used = 0

        func sealColumn() {
            guard !column.isEmpty else { return }
            pageColumns.append(RenderedColumn(chunks: columnChunks(column)))
            column = []
            used = 0
        }

        func sealPage() {
            sealColumn()
            guard !pageColumns.isEmpty else { return }
            pages.append(RenderedPage(columns: pageColumns))
            pageColumns = []
        }

        func advanceColumn() {
            sealColumn()
            if pageColumns.count >= maxColumns {
                sealPage()
            }
        }

        for segment in segments {
            if segment.isAtomic {
                let size = segment.lineCount
                if used > 0 && used + size > capacity {
                    advanceColumn()
                }
                column.append(contentsOf: segment.lines)
                used += size
                if used >= capacity {
                    advanceColumn()
                }
            } else {
                for line in segment.lines {
                    if used >= capacity {
                        advanceColumn()
                    }
                    column.append(line)
                    used += 1
                }
            }
        }

        sealPage()
        return pages.isEmpty ? [RenderedPage(columns: [])] : pages
    }

    public static func visibleLines(
        from tokens: [CifraToken],
        hideTablature: Bool,
        contentMode: ReaderContentMode = .full
    ) -> [[CifraToken]] {
        // Chords-only drops tab staff; lyrics-only still respects the tablature toggle.
        let hideTabs = hideTablature || contentMode == .chordsOnly
        var working = lines(from: tokens)

        if hideTabs {
            var stripped: [[CifraToken]] = []
            var index = 0
            while index < working.count {
                let line = working[index]
                if TabLineClassifier.isTabLine(line) {
                    if let last = stripped.last, TabLineClassifier.isChordOnlyLine(last) {
                        stripped.removeLast()
                    }
                    index += 1
                    continue
                }
                if TabLineClassifier.isTabDecorationLine(line) {
                    index += 1
                    continue
                }
                stripped.append(line)
                index += 1
            }
            working = stripped
        }

        switch contentMode {
        case .full:
            break
        case .lyricsOnly:
            working = working.compactMap { line in
                if TabLineClassifier.isChordOnlyLine(line) { return nil }
                let filtered = line.compactMap { token -> CifraToken? in
                    switch token.kind {
                    case .chord, .tablatureChord:
                        return nil
                    default:
                        return token
                    }
                }
                return filtered.isEmpty ? nil : filtered
            }
        case .chordsOnly:
            working = working.compactMap { line in
                if TabLineClassifier.isBlankLine(line) { return nil }
                let hasChord = line.contains { token in
                    switch token.kind {
                    case .chord, .tablatureChord: return true
                    default: return false
                    }
                }
                guard hasChord || TabLineClassifier.isChordOnlyLine(line) else { return nil }
                let filtered = line.compactMap { token -> CifraToken? in
                    switch token.kind {
                    case .chord, .tablatureChord:
                        return token
                    case .text(let value), .tablatureText(let value):
                        // Keep spacing between chords for rough alignment.
                        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        return trimmed.isEmpty ? token : CifraToken(kind: .text(String(repeating: " ", count: max(value.count, 1))))
                    case .lineBreak:
                        return token
                    }
                }
                return filtered.isEmpty ? nil : filtered
            }
        }

        return collapseBlankLines(working)
    }

    public static func lines(from tokens: [CifraToken]) -> [[CifraToken]] {
        var result: [[CifraToken]] = [[]]
        for token in tokens {
            if case .lineBreak = token.kind {
                result.append([])
            } else {
                result[result.count - 1].append(token)
            }
        }
        return result
    }

    // MARK: - Internals

    private static func columnChunks(_ lines: [[CifraToken]]) -> [RenderedChunk] {
        var chunks: [RenderedChunk] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if TabLineClassifier.startsTabBlock(at: index, in: lines) {
                var block: [[CifraToken]] = []
                if TabLineClassifier.isChordOnlyLine(line),
                   index + 1 < lines.count,
                   TabLineClassifier.isTabLine(lines[index + 1]) {
                    block.append(line)
                    index += 1
                }
                while index < lines.count {
                    let current = lines[index]
                    if TabLineClassifier.isTabLine(current)
                        || TabLineClassifier.isTabDecorationLine(current) {
                        block.append(current)
                        index += 1
                        continue
                    }
                    break
                }
                if !block.isEmpty {
                    chunks.append(.tablature(block))
                }
            } else {
                chunks.append(.plain(line))
                index += 1
            }
        }
        return chunks
    }

    private static func makeSegments(from lines: [[CifraToken]]) -> [LineSegment] {
        var segments: [LineSegment] = []
        var index = 0

        while index < lines.count {
            let line = lines[index]
            if TabLineClassifier.startsTabBlock(at: index, in: lines) {
                var block: [[CifraToken]] = []
                if TabLineClassifier.isChordOnlyLine(line),
                   index + 1 < lines.count,
                   TabLineClassifier.isTabLine(lines[index + 1]) {
                    block.append(line)
                    index += 1
                }
                while index < lines.count {
                    let current = lines[index]
                    if TabLineClassifier.isTabLine(current)
                        || TabLineClassifier.isTabDecorationLine(current) {
                        block.append(current)
                        index += 1
                        continue
                    }
                    break
                }
                if !block.isEmpty {
                    segments.append(LineSegment(lines: block, isAtomic: true))
                }
            } else {
                segments.append(LineSegment(lines: [line], isAtomic: false))
                index += 1
            }
        }

        return segments
    }

    private static func collapseBlankLines(_ lines: [[CifraToken]]) -> [[CifraToken]] {
        var result: [[CifraToken]] = []
        var lastBlank = false
        for line in lines {
            if TabLineClassifier.isBlankLine(line) {
                if lastBlank { continue }
                lastBlank = true
                result.append([])
            } else {
                lastBlank = false
                result.append(line)
            }
        }
        while result.first.map(TabLineClassifier.isBlankLine) == true { result.removeFirst() }
        while result.last.map(TabLineClassifier.isBlankLine) == true { result.removeLast() }
        return result
    }
}
