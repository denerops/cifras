import SwiftUI
import MacCifrasCore

/// Piano diagram for keyboard chord shapes.
/// Cifra Club stores pitch classes in `ChordShape.frets` as 1…12 (C=1 … B=12).
struct KeyboardKeysView: View {
    let shape: ChordShape
    let title: String

    private static let whiteOrder = [1, 3, 5, 6, 8, 10, 12] // C D E F G A B
    private static let blackSlots: [(pitch: Int, afterWhiteIndex: Int)] = [
        (2, 0),  // C#
        (4, 1),  // D#
        (7, 3),  // F#
        (9, 4),  // G#
        (11, 5), // A#
    ]

    private var pitchClasses: Set<Int> {
        Set(
            shape.frets.compactMap { Int($0) }
                .filter { (1...12).contains($0) }
        )
    }

    private var noteLabels: [String] {
        pitchClasses.sorted().map(Self.noteName(for:))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(.primary)

            keyboard
                .frame(width: Self.keyboardWidth, height: Self.whiteKeyHeight)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(.primary.opacity(0.18), lineWidth: 1)
                }

            if !noteLabels.isEmpty {
                Text(noteLabels.joined(separator: "  ·  "))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.chord)
                    .monospacedDigit()
            }

            Text(shape.instrument.displayName)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(minWidth: Self.keyboardWidth + 8)
    }

    private var keyboard: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(Array(Self.whiteOrder.enumerated()), id: \.offset) { _, pitch in
                    whiteKey(active: pitchClasses.contains(pitch), pitch: pitch)
                }
            }

            ForEach(Array(Self.blackSlots.enumerated()), id: \.offset) { _, slot in
                blackKey(active: pitchClasses.contains(slot.pitch), pitch: slot.pitch)
                    .offset(x: blackKeyX(afterWhiteIndex: slot.afterWhiteIndex), y: 0)
            }
        }
    }

    private func whiteKey(active: Bool, pitch: Int) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(active ? AppTheme.chord.opacity(0.88) : Color.white.opacity(0.92))
                .overlay {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.22), lineWidth: 0.8)
                }

            if active {
                Circle()
                    .fill(Color.black.opacity(0.55))
                    .frame(width: 7, height: 7)
                    .padding(.bottom, 8)
            }

            Text(Self.noteName(for: pitch))
                .font(.system(size: 8, weight: active ? .bold : .medium, design: .rounded))
                .foregroundStyle(active ? Color.black.opacity(0.75) : Color.black.opacity(0.35))
                .padding(.bottom, active ? 18 : 6)
        }
        .frame(width: Self.whiteKeyWidth, height: Self.whiteKeyHeight)
    }

    private func blackKey(active: Bool, pitch: Int) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(active ? AppTheme.chord : Color(red: 0.12, green: 0.11, blue: 0.10))
                .overlay {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.45), lineWidth: 0.6)
                }
                .shadow(color: .black.opacity(0.35), radius: 1, y: 1)

            if active {
                Circle()
                    .fill(Color.black.opacity(0.65))
                    .frame(width: 5, height: 5)
                    .padding(.bottom, 6)
            }
        }
        .frame(width: Self.blackKeyWidth, height: Self.blackKeyHeight)
        .accessibilityLabel(Self.noteName(for: pitch))
    }

    private func blackKeyX(afterWhiteIndex: Int) -> CGFloat {
        let whiteCenter = CGFloat(afterWhiteIndex) * Self.whiteKeyWidth + Self.whiteKeyWidth
        return whiteCenter - Self.blackKeyWidth / 2
    }

    private static func noteName(for pitchClass: Int) -> String {
        switch pitchClass {
        case 1: return "C"
        case 2: return "C#"
        case 3: return "D"
        case 4: return "D#"
        case 5: return "E"
        case 6: return "F"
        case 7: return "F#"
        case 8: return "G"
        case 9: return "G#"
        case 10: return "A"
        case 11: return "A#"
        case 12: return "B"
        default: return "?"
        }
    }

    private static let whiteKeyWidth: CGFloat = 26
    private static let whiteKeyHeight: CGFloat = 96
    private static let blackKeyWidth: CGFloat = 16
    private static let blackKeyHeight: CGFloat = 58
    private static var keyboardWidth: CGFloat { whiteKeyWidth * 7 }
}
