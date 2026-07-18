import SwiftUI
import MacCifrasCore

struct ChordBadge: View {
    let model: ChordBadgeModel

    @State private var isHovering = false

    var body: some View {
        Text(model.displayName)
            .fontWeight(.semibold)
            .foregroundStyle(AppTheme.chord)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 1)
            .background {
                if isHovering {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(AppTheme.chord.opacity(0.16))
                }
            }
            .onHover { hovering in
                isHovering = hovering
            }
            // Only mount popover content while hovering — avoids N heavy popover hosts on the page.
            .popover(isPresented: $isHovering, arrowEdge: .bottom) {
                if isHovering {
                    popoverBody
                }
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
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
