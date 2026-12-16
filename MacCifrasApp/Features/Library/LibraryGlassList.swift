import SwiftUI

/// Flat library rows, same as iOS: no glass plate, no dividers — the rows
/// sit directly on the library canvas in a music-app track-list rhythm.
struct LibraryGlassList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    var cornerRadius: CGFloat = 16
    @ViewBuilder var row: (Item) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                row(item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Kept for call-site compatibility; library surfaces are flat now.
    func libraryGlassCard(cornerRadius: CGFloat = 16) -> some View {
        background { Color.clear }
    }
}
