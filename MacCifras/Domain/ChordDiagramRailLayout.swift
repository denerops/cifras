import CoreGraphics
import Foundation

/// How many chord-diagram columns fit beside the cifra, and how wide that rail is.
public struct ChordDiagramRailMetrics: Equatable, Sendable {
    public var columnCount: Int
    public var scale: CGFloat
    public var railWidth: CGFloat
    /// Slot size after `scale`. The unscaled card is `cardWidth / scale`.
    public var cardWidth: CGFloat
    public var cardHeight: CGFloat

    public static let hidden = ChordDiagramRailMetrics(
        columnCount: 0,
        scale: 1,
        railWidth: 0,
        cardWidth: 0,
        cardHeight: 0
    )
}

public enum ChordDiagramRailLayout {
    /// Packs diagrams in reading order (left to right, then the next row).
    /// Uses a single column when every card fits in the height. Adds columns
    /// while `maxRailWidth` allows, so the set can stay on screen together.
    public static func metrics(
        itemCount: Int,
        viewportHeight: CGFloat,
        maxRailWidth: CGFloat,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        spacing: CGFloat = 8,
        horizontalInset: CGFloat = 12,
        verticalInset: CGFloat = 8,
        bottomInset: CGFloat = 0,
        minimumScale: CGFloat = 0.62
    ) -> ChordDiagramRailMetrics {
        guard itemCount > 0, cardWidth > 1, cardHeight > 1 else {
            return .hidden
        }

        let spacing = max(0, spacing)
        let horizontalInset = max(0, horizontalInset)
        let minimumScale = min(1, max(0.3, minimumScale))
        let innerBudget = max(0, maxRailWidth - horizontalInset)

        var scale: CGFloat = 1
        if innerBudget > 0, cardWidth > innerBudget {
            scale = max(minimumScale, innerBudget / cardWidth)
        }

        let scaledWidth = cardWidth * scale
        let scaledHeight = cardHeight * scale

        let columns: Int
        if viewportHeight <= 1 {
            columns = 1
        } else {
            let usableHeight = max(scaledHeight, viewportHeight - verticalInset - max(0, bottomInset))
            let rows = max(1, Int(floor((usableHeight + spacing) / (scaledHeight + spacing))))
            let needed = max(1, Int(ceil(Double(itemCount) / Double(rows))))
            let fitted: Int
            if innerBudget > 0 {
                fitted = max(1, Int(floor((innerBudget + spacing) / (scaledWidth + spacing))))
            } else {
                fitted = 1
            }
            columns = min(needed, fitted)
        }

        let contentWidth = CGFloat(columns) * scaledWidth + CGFloat(max(0, columns - 1)) * spacing
        return ChordDiagramRailMetrics(
            columnCount: columns,
            scale: scale,
            railWidth: contentWidth + horizontalInset,
            cardWidth: scaledWidth,
            cardHeight: scaledHeight
        )
    }

    /// Indices of `itemCount` items laid out left-to-right, then down.
    public static func rows(itemCount: Int, columnCount: Int) -> [[Int]] {
        guard itemCount > 0, columnCount > 0 else { return [] }
        var rows: [[Int]] = []
        var index = 0
        while index < itemCount {
            let end = min(index + columnCount, itemCount)
            rows.append(Array(index..<end))
            index = end
        }
        return rows
    }
}
