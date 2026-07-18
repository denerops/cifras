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
            .foregroundStyle(Color.accentColor)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 1)
            .background(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(isHovering ? Color.accentColor.opacity(0.15) : Color.clear)
            )
            .onHover { hovering in
                isHovering = hovering
            }
            .popover(isPresented: $isHovering, arrowEdge: .bottom) {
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
                    // Keep the popover open while the pointer is over it.
                    isHovering = hovering
                }
            }
    }
}
