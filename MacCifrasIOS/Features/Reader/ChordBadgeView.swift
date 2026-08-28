import MacCifrasCore
import SwiftUI
import UIKit

struct ChordBadge: View {
    let model: ChordBadgeModel

    @State private var isPresented = false
    @State private var badgeFrame: CGRect = .zero
    @State private var arrowEdge: Edge = .top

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
            .background {
                GeometryReader { geo in
                    Color.clear.preference(
                        key: ChordBadgeFrameKey.self,
                        value: geo.frame(in: .global)
                    )
                }
            }
            .onPreferenceChange(ChordBadgeFrameKey.self) { badgeFrame = $0 }
            .contentShape(Rectangle())
            .onTapGesture {
                arrowEdge = Self.preferredArrowEdge(for: badgeFrame)
                isPresented = true
            }
            .popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
                popoverBody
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
        .fixedSize()
        .presentationCompactAdaptation(.popover)
        .presentationSizing(.fitted)
    }

    /// Prefer showing the diagram below the chord; flip above when there isn't room.
    private static func preferredArrowEdge(for frame: CGRect) -> Edge {
        let screenHeight = activeScreenHeight()
        let spaceAbove = max(frame.minY, 0)
        let spaceBelow = max(screenHeight - frame.maxY, 0)
        let needed: CGFloat = 320
        if spaceBelow >= needed { return .top }
        if spaceAbove >= needed { return .bottom }
        return spaceBelow >= spaceAbove ? .top : .bottom
    }

    private static func activeScreenHeight() -> CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        return scene?.screen.bounds.height ?? 800
    }
}

private struct ChordBadgeFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}
