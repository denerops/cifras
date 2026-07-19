import SwiftUI
import MacCifrasCore

struct ReaderView: View {
    @Bindable var model: AppViewModel
    @Bindable var playback: SpotifyPlaybackModel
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
                            .padding(.top, PagePaginator.readerTopPadding)
                            .padding(.bottom, PagePaginator.readerBottomPadding)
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
                .onKeyPress(keys: [.space], phases: .down) { keyPress in
                    // ⌥Space opens library search; bare Space = Spotify play/pause.
                    if keyPress.modifiers.contains(.option) {
                        model.openSearch()
                        return .handled
                    }
                    Task { await playback.togglePlay() }
                    return .handled
                }
                .onKeyPress(.leftArrow) {
                    Task {
                        await playback.seekBy(deltaMs: -SpotifyPlaybackModel.seekStepMs)
                    }
                    return .handled
                }
                .onKeyPress(.rightArrow) {
                    Task {
                        await playback.seekBy(deltaMs: SpotifyPlaybackModel.seekStepMs)
                    }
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

        let linesPerColumn = PagePaginator.linesPerColumn(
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

        let built = PagePaginator.paginate(
            tokens: song.tokens,
            options: PagePaginatorOptions(
                columnCount: model.columnCount,
                linesPerColumn: linesPerColumn,
                hideTablature: model.hideTablature
            )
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
            .buttonStyle(.plain)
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
}
