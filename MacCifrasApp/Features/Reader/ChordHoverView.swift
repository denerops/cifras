import SwiftUI
import MacCifrasCore

struct ChordBadge: View {
    let model: ChordBadgeModel

    @State private var isHoveringBadge = false
    @State private var isHoveringPopover = false
    @State private var isPresented = false
    @State private var dismissTask: Task<Void, Never>?

    private var isHighlighted: Bool {
        isHoveringBadge || isPresented
    }

    var body: some View {
        Text(model.displayName)
            .fontWeight(.semibold)
            .foregroundStyle(AppTheme.chord)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 1)
            .background {
                if isHighlighted {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(AppTheme.chord.opacity(0.16))
                }
            }
            .onHover { hovering in
                isHoveringBadge = hovering
                syncPresentation()
            }
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                popoverBody
            }
            .onChange(of: isPresented) { _, presented in
                if !presented {
                    isHoveringPopover = false
                    dismissTask?.cancel()
                }
            }
            .onDisappear {
                dismissTask?.cancel()
            }
    }

    private var popoverBody: some View {
        ChordDiagramPopoverContent(
            displayName: model.displayName,
            chord: model.chord,
            instrument: model.instrument,
            transposeSemitones: model.transposeSemitones,
            capo: model.capo
        )
        .padding(12)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHoveringPopover = hovering
            syncPresentation()
        }
    }

    /// Keep the diagram up while crossing the gap between the chord and the popover,
    /// and while the pointer is on the diagram (so the shape arrows can be clicked).
    private func syncPresentation() {
        dismissTask?.cancel()
        if isHoveringBadge || isHoveringPopover {
            isPresented = true
            return
        }
        dismissTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            if !isHoveringBadge && !isHoveringPopover {
                isPresented = false
            }
        }
    }
}
