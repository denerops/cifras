import MacCifrasCore
import SwiftUI

/// Every chord diagram for the open song, in song order, including repeated chords.
struct ChordDiagramRail: View {
    let song: SongDocument
    let instrument: InstrumentKind
    let transposeSemitones: Int
    let viewportHeight: CGFloat
    let viewportWidth: CGFloat
    /// Subtracted from the height used to decide how many rows fit.
    var bottomInset: CGFloat = 0
    /// Extra scroll space so the last card can clear overlays such as the mini player.
    var scrollBottomPadding: CGFloat = 0

    @State private var measuredCard = CGSize(width: 220, height: 290)

    private let spacing: CGFloat = 8
    private let horizontalInset: CGFloat = 12
    private let verticalInset: CGFloat = 8

    private struct Entry: Identifiable {
        let id: String
        let badge: ChordBadgeModel
    }

    private var entries: [Entry] {
        ChordPresentation.namesInAppearanceOrder(tokens: song.tokens).enumerated().map { index, name in
            Entry(
                id: "\(index)-\(name)",
                badge: ChordPresentation.resolve(
                    bodyName: name,
                    transposeSemitones: transposeSemitones,
                    song: song,
                    instrument: instrument
                )
            )
        }
    }

    /// Leave at least half the page for the cifra, and a floor so a phone still has lyric room.
    private var maxRailWidth: CGFloat {
        let lyricsFloor: CGFloat = viewportWidth < 700 ? 160 : 340
        return max(0, min(viewportWidth * 0.5, viewportWidth - lyricsFloor))
    }

    private var metrics: ChordDiagramRailMetrics {
        ChordDiagramRailLayout.metrics(
            itemCount: entries.count,
            viewportHeight: viewportHeight,
            maxRailWidth: maxRailWidth,
            cardWidth: measuredCard.width,
            cardHeight: measuredCard.height,
            spacing: spacing,
            horizontalInset: horizontalInset,
            verticalInset: verticalInset,
            bottomInset: bottomInset,
            minimumScale: 1
        )
    }

    var body: some View {
        let layout = metrics
        let rows = ChordDiagramRailLayout.rows(itemCount: entries.count, columnCount: layout.columnCount)

        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: spacing) {
                        ForEach(row, id: \.self) { index in
                            card(entries[index].badge, layout: layout)
                        }
                    }
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, 4)
            .padding(.top, verticalInset)
            .padding(.bottom, max(scrollBottomPadding, bottomInset, verticalInset))
        }
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        .frame(width: layout.railWidth, height: max(viewportHeight, 1), alignment: .topLeading)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(AppTheme.haze)
                .frame(width: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diagramas dos acordes")
        .onPreferenceChange(MaxCardSizeKey.self) { newSize in
            guard newSize.width > 1, newSize.height > 1 else { return }
            guard newSize.width < 480, newSize.height < 560 else { return }
            guard abs(newSize.width - measuredCard.width) > 1
                || abs(newSize.height - measuredCard.height) > 1
            else { return }
            measuredCard = newSize
        }
    }

    private func card(_ badge: ChordBadgeModel, layout: ChordDiagramRailMetrics) -> some View {
        ChordDiagramPopoverContent(
            displayName: badge.displayName,
            chord: badge.chord,
            instrument: badge.instrument,
            transposeSemitones: badge.transposeSemitones,
            capo: badge.capo
        )
        .fixedSize()
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.mist)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(AppTheme.haze, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .overlay {
            GeometryReader { proxy in
                Color.clear.preference(key: MaxCardSizeKey.self, value: proxy.size)
            }
            .allowsHitTesting(false)
        }
        .frame(
            width: layout.cardWidth > 1 ? layout.cardWidth : nil,
            height: layout.cardHeight > 1 ? layout.cardHeight : nil,
            alignment: .top
        )
    }
}

private struct MaxCardSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero

    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        value.width = max(value.width, next.width)
        value.height = max(value.height, next.height)
    }
}
