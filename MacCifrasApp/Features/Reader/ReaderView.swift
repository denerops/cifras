import SwiftUI
import MacCifrasCore

struct ReaderView: View {
    @Bindable var model: AppViewModel
    @State private var pageIndex = 0
    @State private var pageCount = 1
    /// Cached pages with pre-chunked columns — rebuilt only when content/layout inputs change.
    @State private var pages: [RenderedPage] = [RenderedPage(columns: [])]
    @State private var layoutKey: PageLayoutKey?
    @State private var lastViewportHeight: CGFloat = 0
    @FocusState private var isReaderFocused: Bool

    private struct PageLayoutKey: Equatable {
        var songID: String
        var fontSizeTenths: Int
        var columnCount: Int
        var hideTablature: Bool
        var linesPerColumn: Int
    }

    var body: some View {
        Group {
            if let song = model.song {
                GeometryReader { geo in
                    let count = max(pages.count, 1)
                    let safePage = min(pageIndex, count - 1)
                    let page = pages.indices.contains(safePage)
                        ? pages[safePage]
                        : RenderedPage(columns: [])

                    ZStack {
                        ScrollView(.horizontal, showsIndicators: false) {
                            // `.equatable()` skips canvas body while the split-view width animates.
                            ReaderPageCanvas(
                                page: page,
                                fontSize: model.fontSize,
                                transposeSemitones: model.transposeSemitones,
                                instrument: model.selectedInstrument,
                                song: song
                            )
                            .equatable()
                            .padding(.horizontal, 24)
                            .padding(.top, 12)
                            .padding(.bottom, 18)
                            // Center in the full reader width — right chrome/help overlay must not shift this.
                            .frame(minWidth: geo.size.width, maxHeight: .infinity, alignment: .top)
                            .id("\(song.id).p\(safePage)")
                            .transition(.opacity)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

                        pageChrome(pageIndex: safePage, pageCount: count)
                            .fixedSize()
                            .position(
                                x: geo.size.width - Self.pageChromeTrailingInset - Self.pageChromeWidth / 2,
                                y: geo.size.height / 2
                            )
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .onAppear {
                        refreshPages(song: song, height: geo.size.height)
                    }
                    .onChange(of: geo.size.height) { _, height in
                        refreshPages(song: song, height: height)
                    }
                }
                .focusable()
                .focused($isReaderFocused)
                .focusEffectDisabled()
                .onAppear {
                    isReaderFocused = true
                    model.isReaderTitleHidden = false
                }
                .onChange(of: model.song?.id) { _, _ in
                    pageIndex = 0
                    layoutKey = nil
                    isReaderFocused = true
                    if let song = model.song {
                        refreshPages(song: song, height: lastViewportHeight)
                    }
                }
                .onChange(of: model.columnCount) { _, _ in
                    pageIndex = 0
                    invalidatePages(for: song)
                }
                .onChange(of: model.fontSize) { _, _ in
                    pageIndex = 0
                    invalidatePages(for: song)
                }
                .onChange(of: model.hideTablature) { _, _ in
                    pageIndex = 0
                    invalidatePages(for: song)
                }
                .onKeyPress(.leftArrow) {
                    goToPreviousPage()
                    return .handled
                }
                .onKeyPress(.rightArrow) {
                    goToNextPage()
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    goToPreviousPage()
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    goToNextPage()
                    return .handled
                }
                .onKeyPress(.pageUp) {
                    goToPreviousPage()
                    return .handled
                }
                .onKeyPress(.pageDown) {
                    goToNextPage()
                    return .handled
                }
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func invalidatePages(for song: SongDocument) {
        layoutKey = nil
        refreshPages(song: song, height: lastViewportHeight)
    }

    /// Rebuild cached pages only when the layout key changes.
    private func refreshPages(song: SongDocument, height: CGFloat) {
        if height > 0 {
            lastViewportHeight = height
        }
        guard lastViewportHeight > 0 else { return }

        let linesPerColumn = Self.linesPerColumn(
            height: lastViewportHeight,
            fontSize: model.fontSize
        )
        let key = PageLayoutKey(
            songID: song.id,
            fontSizeTenths: Int((model.fontSize * 10).rounded()),
            columnCount: model.columnCount,
            hideTablature: model.hideTablature,
            linesPerColumn: linesPerColumn
        )
        guard key != layoutKey else { return }
        layoutKey = key

        let lines = visibleLines(from: song.tokens)
        let built = Self.buildPages(
            lines: lines,
            columnCount: model.columnCount,
            linesPerColumn: linesPerColumn
        )
        pages = built
        pageCount = max(built.count, 1)
        if pageIndex >= pageCount {
            pageIndex = max(0, pageCount - 1)
        }
    }

    private static let pageChromeWidth: CGFloat = 26
    private static let pageChromeTrailingInset: CGFloat = 14

    private func pageChrome(pageIndex: Int, pageCount: Int) -> some View {
        VStack(spacing: 2) {
            Button {
                goToPreviousPage()
            } label: {
                Image(systemName: "chevron.up")
                    .font(.caption.weight(.semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .disabled(pageIndex <= 0)
            .help("Página anterior (← ou ↑)")

            Text("\(pageIndex + 1)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
            Text("\(pageCount)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
                .contentTransition(.numericText())

            Button {
                goToNextPage()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .disabled(pageIndex + 1 >= pageCount)
            .help("Próxima página (→ ou ↓)")
        }
        .frame(width: Self.pageChromeWidth)
        .padding(.vertical, 6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Página \(pageIndex + 1) de \(pageCount)")
    }

    private func goToPreviousPage() {
        guard pageIndex > 0 else { return }
        withAnimation(.easeOut(duration: 0.14)) {
            pageIndex -= 1
        }
    }

    private func goToNextPage() {
        guard pageIndex + 1 < pageCount else { return }
        withAnimation(.easeOut(duration: 0.14)) {
            pageIndex += 1
        }
    }

    // MARK: - Pagination

    private struct LineSegment {
        var lines: [[CifraToken]]
        var isAtomic: Bool

        var lineCount: Int { lines.count }
    }

    /// Newspaper flow into the requested columns. Chunks tablature blocks while packing.
    static func buildPages(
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

    /// Group contiguous tablature rows (plus leading chord line) for card rendering.
    private static func columnChunks(_ lines: [[CifraToken]]) -> [RenderedChunk] {
        var chunks: [RenderedChunk] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            let startsTab =
                isTabLine(line)
                || isTabDecorationLine(line)
                || (isChordOnlyLine(line)
                    && index + 1 < lines.count
                    && isTabLine(lines[index + 1]))

            if startsTab {
                var block: [[CifraToken]] = []
                if isChordOnlyLine(line), index + 1 < lines.count, isTabLine(lines[index + 1]) {
                    block.append(line)
                    index += 1
                }
                while index < lines.count {
                    let current = lines[index]
                    if isTabLine(current) || isTabDecorationLine(current) {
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
            let startsTabBlock =
                isTabLine(line)
                || isTabDecorationLine(line)
                || (isChordOnlyLine(line)
                    && index + 1 < lines.count
                    && isTabLine(lines[index + 1]))

            if startsTabBlock {
                var block: [[CifraToken]] = []
                if isChordOnlyLine(line), index + 1 < lines.count, isTabLine(lines[index + 1]) {
                    block.append(line)
                    index += 1
                }
                // Only contiguous tab/decoration rows — a blank line ends the block so
                // separate tablatures can sit in different columns.
                while index < lines.count {
                    let current = lines[index]
                    if isTabLine(current) || isTabDecorationLine(current) {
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
            if isBlankLine(line) {
                if lastBlank { continue }
                lastBlank = true
                result.append([])
            } else {
                lastBlank = false
                result.append(line)
            }
        }
        while result.first.map(isBlankLine) == true { result.removeFirst() }
        while result.last.map(isBlankLine) == true { result.removeLast() }
        return result
    }

    static func linesPerColumn(height: CGFloat, fontSize: Double) -> Int {
        // Small bottom inset so the last line isn't clipped — keep packing dense.
        let verticalChrome: CGFloat = 12 + 18
        let available = max(height - verticalChrome, 48)
        let rowHeight = CGFloat(fontSize) * 1.22 + 4
        return max(1, Int(floor(available / rowHeight)))
    }

    // MARK: - Line filtering

    private func visibleLines(from tokens: [CifraToken]) -> [[CifraToken]] {
        let all = lines(from: tokens)
        guard model.hideTablature else { return Self.collapseBlankLines(all) }

        var result: [[CifraToken]] = []
        var index = 0
        while index < all.count {
            let line = all[index]
            if Self.isTabLine(line) {
                if let last = result.last, Self.isChordOnlyLine(last) {
                    result.removeLast()
                }
                index += 1
                continue
            }
            if Self.isTabDecorationLine(line) {
                index += 1
                continue
            }
            result.append(line)
            index += 1
        }
        return Self.collapseBlankLines(result)
    }

    private func lines(from tokens: [CifraToken]) -> [[CifraToken]] {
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

    private static func lineText(_ line: [CifraToken]) -> String {
        line.compactMap { token -> String? in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                return value
            default:
                return nil
            }
        }.joined()
    }

    private static func isBlankLine(_ line: [CifraToken]) -> Bool {
        guard !line.isEmpty else { return true }
        return line.allSatisfy { token in
            switch token.kind {
            case .text(let value), .tablatureText(let value):
                return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .lineBreak:
                return true
            case .chord, .tablatureChord:
                return false
            }
        }
    }

    private static func isTabLine(_ line: [CifraToken]) -> Bool {
        line.contains(where: \.isTablature) || looksLikeLegacyTabLine(line)
    }

    private static func looksLikeLegacyTabLine(_ line: [CifraToken]) -> Bool {
        let text = lineText(line).trimmingCharacters(in: .whitespaces)
        return text.range(of: #"^[EADGBCe]\|"#, options: .regularExpression) != nil
    }

    private static func isChordOnlyLine(_ line: [CifraToken]) -> Bool {
        guard !line.isEmpty else { return false }
        return line.allSatisfy { token in
            switch token.kind {
            case .chord, .tablatureChord:
                return true
            case .text(let value), .tablatureText(let value):
                return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .lineBreak:
                return true
            }
        }
    }

    private static func isTabDecorationLine(_ line: [CifraToken]) -> Bool {
        let text = lineText(line).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            scalar == "↓" || scalar == "↑" || CharacterSet.whitespaces.contains(scalar)
        }
    }
}
