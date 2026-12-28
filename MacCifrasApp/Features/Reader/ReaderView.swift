import AppKit
import SwiftUI
import MacCifrasCore

struct ReaderView: View {
    @Bindable var model: AppViewModel
    @Bindable var playback: SpotifyPlaybackModel
    @State private var pageIndex = 0
    @State private var pageCount = 1
    @State private var pages: [RenderedPage] = [RenderedPage(columns: [])]
    @State private var continuousPage: RenderedPage = RenderedPage(columns: [])
    @State private var layoutKey: PageLayoutKey?
    @State private var lastViewportHeight: CGFloat = 0
    @State private var lastLyricsWidth: CGFloat = 0
    @State private var scrollAnchor = 0
    @State private var autoScrollTask: Task<Void, Never>?
    @FocusState private var isReaderFocused: Bool

    private struct PageLayoutKey: Equatable {
        var songID: String
        var fontSizeTenths: Int
        var columnCount: Int
        var hideTablature: Bool
        var hideChords: Bool
        var scrollMode: ReaderScrollMode
        var linesPerColumn: Int
        var widthTenths: Int
        var transposeSemitones: Int
        var simplifyChords: Bool
    }

    var body: some View {
        Group {
            if let song = model.song {
                readerSurface(song: song)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func readerSurface(song: SongDocument) -> some View {
        Group {
            if model.partituraSession.isShowing {
                PartituraReaderView(
                    session: model.partituraSession,
                    transposeSemitones: model.transposeSemitones,
                    metronomeBPM: model.metronomeBPM,
                    onUseTempo: { tempo in
                        model.metronomeBPM = tempo
                        model.metronome.setBPM(tempo)
                    }
                )
            } else {
                cifraSurface(song: song)
            }
        }
    }

    private func cifraSurface(song: SongDocument) -> some View {
        GeometryReader { geo in
            HStack(alignment: .top, spacing: 0) {
                if showsChordDiagrams(for: song) {
                    ChordDiagramRail(
                        song: song,
                        instrument: model.selectedInstrument,
                        transposeSemitones: model.transposeSemitones,
                        viewportHeight: geo.size.height,
                        viewportWidth: geo.size.width,
                        bottomInset: 12,
                        scrollBottomPadding: PagePaginator.readerBottomPadding
                    )
                }

                GeometryReader { lyricsGeo in
                    lyrics(song: song, width: lyricsGeo.size.width, height: lyricsGeo.size.height)
                        .frame(width: lyricsGeo.size.width, height: lyricsGeo.size.height)
                        .onAppear {
                            lastLyricsWidth = lyricsGeo.size.width
                            refreshLayout(song: song, height: lastViewportHeight)
                        }
                        .onChange(of: lyricsGeo.size.width) { _, width in
                            lastLyricsWidth = width
                            refreshLayout(song: song, height: lastViewportHeight)
                        }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.smooth(duration: 0.2), value: model.hideChordDiagrams)
            .onAppear {
                refreshLayout(song: song, height: geo.size.height)
            }
            .onChange(of: geo.size.height) { _, height in
                refreshLayout(song: song, height: height)
            }
        }
        .focusable()
        .focused($isReaderFocused)
        .focusEffectDisabled()
        .onAppear {
            isReaderFocused = true
            model.isReaderTitleHidden = false
            syncAutoScrollTask()
        }
        .onDisappear {
            stopAutoScrollTask()
        }
        .onChange(of: model.song?.id) { _, _ in
            resetForSongChange()
        }
        .onChange(of: model.columnCount) { _, _ in
            pageIndex = 0
            invalidateLayout(for: song)
        }
        .onChange(of: model.fontSize) { _, _ in
            pageIndex = 0
            invalidateLayout(for: song)
        }
        .onChange(of: model.hideTablature) { _, _ in
            pageIndex = 0
            invalidateLayout(for: song)
        }
        .onChange(of: model.hideChords) { _, _ in
            pageIndex = 0
            scrollAnchor = 0
            invalidateLayout(for: song)
        }
        .onChange(of: model.contentMode) { _, _ in
            pageIndex = 0
            scrollAnchor = 0
            invalidateLayout(for: song)
        }
        .onChange(of: model.simplifyChords) { _, _ in
            pageIndex = 0
            invalidateLayout(for: song)
        }
        .onChange(of: model.transposeSemitones) { _, _ in
            invalidateLayout(for: song)
        }
        .onChange(of: model.scrollMode) { _, _ in
            pageIndex = 0
            scrollAnchor = 0
            invalidateLayout(for: song)
            syncAutoScrollTask()
        }
        .onChange(of: model.isAutoScrolling) { _, _ in
            syncAutoScrollTask()
        }
        .onChange(of: model.scrollSpeed) { _, _ in
            if model.isAutoScrolling {
                syncAutoScrollTask()
            }
        }
        .modifier(ReaderKeyHandlers(
            model: model,
            playback: playback,
            onPreviousPage: goToPreviousPage,
            onNextPage: goToNextPage
        ))
    }

    private func resetForSongChange() {
        pageIndex = 0
        scrollAnchor = 0
        layoutKey = nil
        isReaderFocused = true
        if let song = model.song {
            refreshLayout(song: song, height: lastViewportHeight)
        }
        syncAutoScrollTask()
    }

    private func showsChordDiagrams(for song: SongDocument) -> Bool {
        !model.hideChordDiagrams
            && !ChordPresentation.namesInAppearanceOrder(tokens: song.tokens).isEmpty
    }

    @ViewBuilder
    private func lyrics(song: SongDocument, width: CGFloat, height: CGFloat) -> some View {
        if model.scrollMode == .continuous {
            continuousReader(song: song, width: width)
        } else {
            pagedReader(song: song, width: width, height: height)
        }
    }

    @ViewBuilder
    private func pagedReader(song: SongDocument, width: CGFloat, height: CGFloat) -> some View {
        let count = max(pages.count, 1)
        let safePage = min(pageIndex, count - 1)
        let page = pages.indices.contains(safePage)
            ? pages[safePage]
            : RenderedPage(columns: [])

        ZStack {
            ScrollView(.horizontal, showsIndicators: false) {
                ReaderPageCanvas(
                    page: page,
                    fontSize: model.fontSize,
                    transposeSemitones: model.transposeSemitones,
                    instrument: model.selectedInstrument,
                    song: song,
                    simplifyChords: model.simplifyChords
                )
                .equatable()
                .padding(.horizontal, 24)
                .padding(.top, PagePaginator.readerTopPadding)
                .padding(.bottom, PagePaginator.readerBottomPadding)
                .frame(minWidth: width, maxHeight: .infinity, alignment: .top)
                .id("\(song.id).p\(safePage)")
                .transition(.opacity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

            pageChrome(pageIndex: safePage, pageCount: count)
                .fixedSize()
                .position(
                    x: width - Self.pageChromeTrailingInset - Self.pageChromeWidth / 2,
                    y: height / 2
                )
        }
    }

    @ViewBuilder
    private func continuousReader(song: SongDocument, width: CGFloat) -> some View {
        let chunks = continuousPage.columns.first?.chunks ?? []

        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                ContinuousScrollCanvas(
                    chunks: chunks,
                    fontSize: model.fontSize,
                    transposeSemitones: model.transposeSemitones,
                    instrument: model.selectedInstrument,
                    song: song,
                    simplifyChords: model.simplifyChords
                )
                .equatable()
                .padding(.horizontal, 24)
                .padding(.top, PagePaginator.readerTopPadding)
                .padding(.bottom, PagePaginator.readerBottomPadding)
                .frame(minWidth: width, maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: scrollAnchor) { _, newValue in
                withAnimation(.linear(duration: 0.12)) {
                    proxy.scrollTo(Self.scrollID(newValue), anchor: .top)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if model.isAutoScrolling {
                Label("Auto-scroll", systemImage: "arrow.down")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .padding(16)
            }
        }
    }

    private func maxLineColumns() -> Int {
        guard lastLyricsWidth > 0 else { return 0 }
        let font = NSFont.monospacedSystemFont(ofSize: model.fontSize, weight: .regular)
        let charWidth = ("MMMMMMMMMM" as NSString)
            .size(withAttributes: [.font: font]).width / 10
        guard charWidth > 0 else { return 0 }
        let columns = model.scrollMode == .continuous
            ? 1
            : max(1, min(model.columnCount, 3))
        let spacing: CGFloat = 36
        let avail = lastLyricsWidth - 48 - spacing * CGFloat(columns - 1)
        return max(8, Int(floor((avail / CGFloat(columns)) / charWidth)))
    }

    private func invalidateLayout(for song: SongDocument) {
        layoutKey = nil
        refreshLayout(song: song, height: lastViewportHeight)
    }

    private func refreshLayout(song: SongDocument, height: CGFloat) {
        if height > 0 {
            lastViewportHeight = height
        }
        guard lastViewportHeight > 0 else { return }

        let linesPerColumn = PagePaginator.linesPerColumn(
            height: lastViewportHeight,
            fontSize: model.fontSize
        )
        let key = PageLayoutKey(
            songID: song.id,
            fontSizeTenths: Int((model.fontSize * 10).rounded()),
            columnCount: model.columnCount,
            hideTablature: model.hideTablature,
            hideChords: model.hideChords,
            scrollMode: model.scrollMode,
            linesPerColumn: linesPerColumn,
            widthTenths: Int((lastLyricsWidth * 10).rounded()),
            transposeSemitones: model.transposeSemitones,
            simplifyChords: model.simplifyChords
        )
        guard key != layoutKey else { return }
        layoutKey = key

        let options = PagePaginatorOptions(
            columnCount: model.scrollMode == .continuous ? 1 : model.columnCount,
            linesPerColumn: model.scrollMode == .continuous ? 10_000 : linesPerColumn,
            hideTablature: model.hideTablature,
            contentMode: model.displayedContentMode,
            maxLineColumns: maxLineColumns(),
            transposeSemitones: model.transposeSemitones
        )
        let built = PagePaginator.paginate(tokens: song.tokens, options: options)

        if model.scrollMode == .continuous {
            continuousPage = built.first ?? RenderedPage(columns: [])
            pages = [continuousPage]
            pageCount = 1
            pageIndex = 0
        } else {
            pages = built
            pageCount = max(built.count, 1)
            if pageIndex >= pageCount {
                pageIndex = max(0, pageCount - 1)
            }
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
            .buttonStyle(.interactiveIcon)
            .disabled(pageIndex <= 0)
            .help("Página anterior (↑)")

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
            .buttonStyle(.interactiveIcon)
            .disabled(pageIndex + 1 >= pageCount)
            .help("Próxima página (↓)")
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

    private static func scrollID(_ index: Int) -> String {
        "scroll-line-\(index)"
    }

    private func syncAutoScrollTask() {
        stopAutoScrollTask()
        guard model.scrollMode == .continuous, model.isAutoScrolling else { return }

        let chunkCount = continuousPage.columns.first?.chunks.count ?? 0
        guard chunkCount > 1 else {
            model.isAutoScrolling = false
            return
        }

        autoScrollTask = Task { @MainActor in
            while !Task.isCancelled {
                let seconds = max(0.12, 0.9 / model.scrollSpeed)
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                guard model.isAutoScrolling, model.scrollMode == .continuous else { return }

                let maxIndex = max((continuousPage.columns.first?.chunks.count ?? 1) - 1, 0)
                if scrollAnchor >= maxIndex {
                    model.isAutoScrolling = false
                    return
                }
                scrollAnchor += 1
            }
        }
    }

    private func stopAutoScrollTask() {
        autoScrollTask?.cancel()
        autoScrollTask = nil
    }
}

private struct ReaderKeyHandlers: ViewModifier {
    @Bindable var model: AppViewModel
    @Bindable var playback: SpotifyPlaybackModel
    var onPreviousPage: () -> Void
    var onNextPage: () -> Void

    func body(content: Content) -> some View {
        content
            .onKeyPress(keys: [.space], phases: .down) { keyPress in
                if keyPress.modifiers.contains(.option) {
                    model.openSearch()
                    return .handled
                }
                Task { await playback.togglePlay() }
                return .handled
            }
            .onKeyPress(keys: [KeyEquivalent("s"), KeyEquivalent("S")], phases: .down) { _ in
                guard model.scrollMode == .continuous else { return .ignored }
                model.toggleAutoScroll()
                return .handled
            }
            .onKeyPress(.leftArrow) {
                Task { await playback.seekBy(deltaMs: -SpotifyPlaybackModel.seekStepMs) }
                return .handled
            }
            .onKeyPress(.rightArrow) {
                Task { await playback.seekBy(deltaMs: SpotifyPlaybackModel.seekStepMs) }
                return .handled
            }
            .onKeyPress(.upArrow) {
                guard model.scrollMode == .pages else { return .ignored }
                onPreviousPage()
                return .handled
            }
            .onKeyPress(.downArrow) {
                guard model.scrollMode == .pages else { return .ignored }
                onNextPage()
                return .handled
            }
            .onKeyPress(.pageUp) {
                guard model.scrollMode == .pages else { return .ignored }
                onPreviousPage()
                return .handled
            }
            .onKeyPress(.pageDown) {
                guard model.scrollMode == .pages else { return .ignored }
                onNextPage()
                return .handled
            }
    }
}
