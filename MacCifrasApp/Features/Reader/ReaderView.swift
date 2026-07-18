import SwiftUI
import MacCifrasCore

struct ReaderView: View {
    @Bindable var model: AppViewModel
    @State private var pageIndex = 0
    @State private var pageCount = 1
    @FocusState private var isReaderFocused: Bool

    var body: some View {
        Group {
            if let song = model.song {
                GeometryReader { geo in
                    let lines = visibleLines(from: song.tokens)
                    let linesPerColumn = Self.linesPerColumn(
                        height: geo.size.height,
                        fontSize: model.fontSize
                    )
                    let pages = Self.buildPages(
                        lines: lines,
                        columnCount: model.columnCount,
                        linesPerColumn: linesPerColumn
                    )
                    let count = max(pages.count, 1)
                    let safePage = min(pageIndex, count - 1)
                    let currentColumns = pages.isEmpty ? [[[CifraToken]]]() : pages[safePage]

                    ZStack(alignment: .trailing) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            pageContent(currentColumns)
                                .padding(.horizontal, 20)
                                .padding(.trailing, 40)
                                .padding(.top, 12)
                                // Center the column group in the viewport (not the text inside).
                                .frame(minWidth: geo.size.width, maxHeight: .infinity, alignment: .top)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

                        // Sibling of the ScrollView so page changes / horizontal scroll never shift it.
                        pageChrome(pageIndex: safePage, pageCount: count)
                            .padding(.trailing, 10)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .onAppear {
                        pageCount = count
                        if pageIndex >= count { pageIndex = count - 1 }
                    }
                    .onChange(of: count) { _, newCount in
                        pageCount = newCount
                        if pageIndex >= newCount {
                            pageIndex = max(0, newCount - 1)
                        }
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
                    isReaderFocused = true
                }
                .onChange(of: model.columnCount) { _, _ in pageIndex = 0 }
                .onChange(of: model.fontSize) { _, _ in pageIndex = 0 }
                .onChange(of: model.hideTablature) { _, _ in pageIndex = 0 }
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

    @ViewBuilder
    private func pageContent(_ columns: [[[CifraToken]]]) -> some View {
        HStack(alignment: .top, spacing: 36) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, columnLines in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(Self.columnChunks(columnLines).enumerated()), id: \.offset) { _, chunk in
                        switch chunk {
                        case .plain(let line):
                            lineView(line)
                        case .tablature(let tabLines):
                            TablatureBlockView(
                                lines: tabLines,
                                fontSize: model.fontSize,
                                displayName: { model.displayName(for: $0) },
                                chord: { model.chord(for: $0) },
                                instrument: model.selectedInstrument
                            )
                        }
                    }
                }
                // Intrinsic width keeps monospace spacing; text stays left-aligned in each column.
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .font(.system(size: model.fontSize, design: .monospaced))
        .textSelection(.enabled)
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private enum ColumnChunk {
        case plain([CifraToken])
        case tablature([[CifraToken]])
    }

    /// Group contiguous tablature rows (plus leading chord line) for card rendering.
    private static func columnChunks(_ lines: [[CifraToken]]) -> [ColumnChunk] {
        var chunks: [ColumnChunk] = []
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
            Text("\(pageCount)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)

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
        .frame(width: 26)
        .padding(.vertical, 6)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(0.9)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Página \(pageIndex + 1) de \(pageCount)")
    }

    private func goToPreviousPage() {
        guard pageIndex > 0 else { return }
        withAnimation(.smooth(duration: 0.18)) {
            pageIndex -= 1
        }
    }

    private func goToNextPage() {
        guard pageIndex + 1 < pageCount else { return }
        withAnimation(.smooth(duration: 0.18)) {
            pageIndex += 1
        }
    }

    private func lineView(_ lineTokens: [CifraToken]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if lineTokens.isEmpty {
                Text(" ")
                    .foregroundStyle(.clear)
            } else {
                ForEach(Array(lineTokens.enumerated()), id: \.offset) { _, token in
                    tokenView(token)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func tokenView(_ token: CifraToken) -> some View {
        switch token.kind {
        case .text(let text):
            Text(text)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        case .tablatureText(let text):
            // Fallback when a tab row isn't grouped into a block.
            Text(TablatureBlockView.styledStaff(text))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        case .chord(let name), .tablatureChord(let name):
            ChordBadge(
                originalName: name,
                displayName: model.displayName(for: name),
                chord: model.chord(for: name),
                instrument: model.selectedInstrument
            )
        case .lineBreak:
            EmptyView()
        }
    }

    // MARK: - Pagination

    private struct LineSegment {
        var lines: [[CifraToken]]
        var isAtomic: Bool

        var lineCount: Int { lines.count }
    }

    /// Newspaper flow into the requested columns. Each tablature block stays in one column
    /// (may fill that column), but separate blocks can land in different columns.
    static func buildPages(
        lines: [[CifraToken]],
        columnCount: Int,
        linesPerColumn: Int
    ) -> [[[[CifraToken]]]] {
        let maxColumns = max(1, min(columnCount, 3))
        let capacity = max(1, linesPerColumn)
        let compacted = collapseBlankLines(lines)
        guard !compacted.isEmpty else { return [[[]]] }

        let segments = makeSegments(from: compacted)
        var pages: [[[[CifraToken]]]] = []
        var page: [[[CifraToken]]] = []
        var column: [[CifraToken]] = []
        var used = 0

        func sealColumn() {
            guard !column.isEmpty else { return }
            page.append(column)
            column = []
            used = 0
        }

        func sealPage() {
            sealColumn()
            guard !page.isEmpty else { return }
            pages.append(page)
            page = []
        }

        func advanceColumn() {
            sealColumn()
            if page.count >= maxColumns {
                sealPage()
            }
        }

        for segment in segments {
            if segment.isAtomic {
                let size = segment.lineCount
                // Keep the whole block in one column; move only when it no longer fits.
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
        return pages.isEmpty ? [[[]]] : pages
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
        // Page chrome sits on the trailing edge now — use nearly full height.
        let padding: CGFloat = 20
        let available = max(height - padding, 48)
        let rowHeight = CGFloat(fontSize) * 1.18 + 2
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
