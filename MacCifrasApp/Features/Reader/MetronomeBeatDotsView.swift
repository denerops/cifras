import SwiftUI
import MacCifrasCore

struct MetronomeBeatDotsView: View {
    let beatCount: Int
    let currentBeat: Int
    var isRunning: Bool = false
    var spacing: CGFloat = 8
    var downbeatSize: CGFloat = 11
    var beatSize: CGFloat = 9

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(1...max(beatCount, 1), id: \.self) { beat in
                let isCurrent = currentBeat == beat
                let isDownbeat = MetronomeMeter.isDownbeat(beat)
                Circle()
                    .fill(isCurrent ? AppTheme.accent : Color.secondary.opacity(isDownbeat ? 0.42 : 0.22))
                    .frame(
                        width: isDownbeat ? downbeatSize : beatSize,
                        height: isDownbeat ? downbeatSize : beatSize
                    )
                    .scaleEffect(isCurrent ? 1.18 : 1)
            }
        }
        .animation(.easeOut(duration: 0.08), value: currentBeat)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Batidas do compasso")
        .accessibilityValue(
            isRunning
                ? "Batida \(currentBeat) de \(beatCount)"
                : "Parado"
        )
    }
}
