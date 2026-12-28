import MacCifrasCore
import SwiftUI
import UIKit

struct ReaderView: View {
    @Bindable var model: AppViewModel
    /// Tap on a non-interactive part of the cifra (toggles the main bar).
    var onEmptyTap: () -> Void = {}
    @State private var continuousPage: RenderedPage = RenderedPage(columns: [])
    @State private var layoutKey: PageLayoutKey?
    @State private var lastLyricsWidth: CGFloat = 0
    @State private var scrollAnchor = 0
    @State private var autoScrollTask: Task<Void, Never>?

    private let horizontalPadding: CGFloat = 16

    private struct PageLayoutKey: Equatable {
        var songID: String
        var fontSizeTenths: Int
        var hideTablature: Bool
        var hideChords: Bool
        var widthTenths: Int
        var transposeSemitones: Int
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
                        scrollBottomPadding: 24
                    )
                }

                GeometryReader { lyricsGeo in
                    continuousReader(song: song, width: lyricsGeo.size.width)
                        .frame(width: lyricsGeo.size.width, height: lyricsGeo.size.height)
                        .onAppear {
                            lastLyricsWidth = lyricsGeo.size.width
                            refreshLayout(song: song)
                        }
                        .onChange(of: lyricsGeo.size.width) { _, width in
                            lastLyricsWidth = width
                            refreshLayout(song: song)
                        }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.smooth(duration: 0.2), value: model.hideChordDiagrams)
            .onAppear {
                refreshLayout(song: song)
            }
        }
        .onAppear {
            syncAutoScrollTask()
        }
        .onDisappear {
            stopAutoScrollTask()
        }
        .onChange(of: model.song?.id) { _, _ in
            scrollAnchor = 0
            layoutKey = nil
            if let song = model.song {
                refreshLayout(song: song)
            }
            syncAutoScrollTask()
        }
        .onChange(of: model.fontSize) { _, _ in
            invalidateLayout()
        }
        .onChange(of: model.hideTablature) { _, _ in
            invalidateLayout()
        }
        .onChange(of: model.hideChords) { _, _ in
            scrollAnchor = 0
            invalidateLayout()
        }
        .onChange(of: model.contentMode) { _, _ in
            scrollAnchor = 0
            invalidateLayout()
        }
        .onChange(of: model.simplifyChords) { _, _ in
            invalidateLayout()
        }
        .onChange(of: model.transposeSemitones) { _, _ in
            invalidateLayout()
        }
        .onChange(of: model.isAutoScrolling) { _, _ in
            syncAutoScrollTask()
        }
        .onChange(of: model.scrollSpeed) { _, _ in
            if model.isAutoScrolling {
                syncAutoScrollTask()
            }
        }
    }

    private func showsChordDiagrams(for song: SongDocument) -> Bool {
        !model.hideChordDiagrams
            && !ChordPresentation.namesInAppearanceOrder(tokens: song.tokens).isEmpty
    }

    @ViewBuilder
    private func continuousReader(song: SongDocument, width: CGFloat) -> some View {
        let chunks = continuousPage.columns.first?.chunks ?? []
        let contentWidth = max(width - horizontalPadding * 2, 1)

        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 8) {
                    WindowTitleLabel(
                        title: song.title,
                        artistName: song.artist,
                        onArtistTap: { model.openArtistForCurrentSong() }
                    )
                    ContinuousScrollCanvas(
                        chunks: chunks,
                        fontSize: model.fontSize,
                        transposeSemitones: model.transposeSemitones,
                        instrument: model.selectedInstrument,
                        song: song,
                        contentWidth: contentWidth,
                        simplifyChords: model.simplifyChords
                    )
                    .equatable()
                    .frame(width: contentWidth, alignment: .topLeading)
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.top, PagePaginator.readerTopPadding)
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onTapGesture {
                onEmptyTap()
            }
            .onChange(of: scrollAnchor) { _, newValue in
                withAnimation(.linear(duration: 0.12)) {
                    proxy.scrollTo(Self.scrollID(newValue), anchor: .top)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            VStack(alignment: .trailing, spacing: 8) {
                if model.isAutoScrolling {
                    Label("Auto-scroll", systemImage: "arrow.down")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                ReaderMetronomeDots(metronome: model.metronome)
            }
            .padding(16)
        }
        .overlay(alignment: .bottom) {
            performanceBar
        }
    }

    @ViewBuilder
    private var performanceBar: some View {
        if let index = model.performanceIndex, model.performanceSongs.count > 1 {
            HStack(spacing: 14) {
                Button {
                    model.openPerformanceSong(offset: -1)
                } label: {
                    Image(systemName: "backward.fill")
                }
                .disabled(index == 0)
                .accessibilityLabel("Música anterior")

                VStack(spacing: 1) {
                    Text("\(index + 1) de \(model.performanceSongs.count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                    if let name = model.performancePlaylistName {
                        Text(name)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Button {
                    model.openPerformanceSong(offset: 1)
                } label: {
                    Image(systemName: "forward.fill")
                }
                .disabled(index >= model.performanceSongs.count - 1)
                .accessibilityLabel("Próxima música")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .glassEffect(.regular.interactive(), in: .capsule)
            .padding(.bottom, 14)
        }
    }

    private func invalidateLayout() {
        layoutKey = nil
        if let song = model.song {
            refreshLayout(song: song)
        }
    }

    private func maxLineColumns() -> Int {
        guard lastLyricsWidth > 0 else { return 0 }
        let font = UIFont.monospacedSystemFont(ofSize: model.fontSize, weight: .regular)
        let charWidth = ("MMMMMMMMMM" as NSString)
            .size(withAttributes: [.font: font]).width / 10
        guard charWidth > 0 else { return 0 }
        let contentWidth = lastLyricsWidth - horizontalPadding * 2
        return max(8, Int(floor(contentWidth / charWidth)))
    }

    private func refreshLayout(song: SongDocument) {
        let key = PageLayoutKey(
            songID: song.id,
            fontSizeTenths: Int((model.fontSize * 10).rounded()),
            hideTablature: model.hideTablature,
            hideChords: model.hideChords,
            widthTenths: Int((lastLyricsWidth * 10).rounded()),
            transposeSemitones: model.transposeSemitones
        )
        guard key != layoutKey else { return }
        layoutKey = key

        let options = PagePaginatorOptions(
            columnCount: 1,
            linesPerColumn: 10_000,
            hideTablature: model.hideTablature,
            contentMode: model.displayedContentMode,
            maxLineColumns: maxLineColumns(),
            transposeSemitones: model.transposeSemitones
        )
        let built = PagePaginator.paginate(tokens: song.tokens, options: options)
        continuousPage = built.first ?? RenderedPage(columns: [])
    }

    private static func scrollID(_ index: Int) -> String {
        "scroll-line-\(index)"
    }

    private func syncAutoScrollTask() {
        stopAutoScrollTask()
        guard model.isAutoScrolling else { return }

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
                let next = scrollAnchor + 1
                if next >= chunkCount {
                    model.isAutoScrolling = false
                    return
                }
                scrollAnchor = next
            }
        }
    }

    private func stopAutoScrollTask() {
        autoScrollTask?.cancel()
        autoScrollTask = nil
    }
}

/// Observes the clock on its own, so each beat does not rebuild the cifra.
private struct ReaderMetronomeDots: View {
    var metronome: MetronomeEngine

    var body: some View {
        if metronome.isRunning {
            HStack(spacing: 6) {
                ForEach(1...metronome.beatsPerMeasure, id: \.self) { beat in
                    let isCurrent = metronome.currentBeat == beat
                    Circle()
                        .fill(isCurrent ? AppTheme.accent : Color.white.opacity(0.25))
                        .frame(width: beat == 1 ? 10 : 8, height: beat == 1 ? 10 : 8)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .glassEffect(.regular, in: .capsule)
            .accessibilityLabel("Metrônomo, batida \(metronome.currentBeat) de \(metronome.beatsPerMeasure)")
        }
    }
}
