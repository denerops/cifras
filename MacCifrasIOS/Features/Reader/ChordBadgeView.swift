import MacCifrasCore
import SwiftUI

struct ChordBadge: View {
    let model: ChordBadgeModel

    @State private var isPresented = false

    var body: some View {
        Text(model.displayName)
            .fontWeight(.semibold)
            .foregroundStyle(AppTheme.chord)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 1)
            .background {
                if isPresented {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(AppTheme.chord.opacity(0.16))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isPresented = true
            }
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                popoverBody
                    .presentationCompactAdaptation(.popover)
            }
    }

    private var popoverBody: some View {
        ChordDiagramPopoverContent(
            displayName: model.displayName,
            chord: model.chord,
            instrument: model.instrument
        )
        .padding(4)
    }
}
