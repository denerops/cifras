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

    @ViewBuilder
    private var popoverBody: some View {
        Group {
            if let shape = model.chord?.preferredShape(for: model.instrument) {
                FretboardView(shape: shape, title: model.displayName)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.displayName)
                        .font(.headline)
                    Text("Sem diagrama para este instrumento.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
            }
        }
        .padding(4)
    }
}
