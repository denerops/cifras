import SwiftUI
import MacCifrasCore

struct ChordBadge: View {
    let originalName: String
    let displayName: String
    let chord: Chord?
    let instrument: InstrumentKind

    @State private var isHovering = false

    var body: some View {
        Text(displayName)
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
            if let shape = chord?.preferredShape(for: instrument) {
                FretboardView(shape: shape, title: displayName)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(displayName)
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
