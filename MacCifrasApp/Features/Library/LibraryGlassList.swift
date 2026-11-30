import SwiftUI

/// Grouped library rows on one Liquid Glass plate.
///
/// The plate is a background, not a wrapper: row text stays sharp, and the
/// glass samples the atmosphere behind the scroll view. A single non-lazy
/// stack keeps the plate the same shape as the whole list.
struct LibraryGlassList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    var cornerRadius: CGFloat = 16
    @ViewBuilder var row: (Item) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item)
                if index < items.count - 1 {
                    Divider()
                        .opacity(0.35)
                        .padding(.leading, 12)
                }
            }
        }
        .padding(.vertical, 4)
        .background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.clear)
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        }
    }
}

extension View {
    /// Liquid Glass plate behind this view, so labels are not refracted.
    func libraryGlassCard(cornerRadius: CGFloat = 16) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.clear)
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        }
    }
}
