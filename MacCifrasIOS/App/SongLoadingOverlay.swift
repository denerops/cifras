import SwiftUI

/// Full-bleed loading veil that matches the dark ambient canvas + leaf accent.
struct SongLoadingOverlay: View {
    var message: String = "Abrindo cifra…"

    var body: some View {
        ZStack {
            AppTheme.canvas.opacity(0.78)
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    AppTheme.accent.opacity(0.10),
                    Color.clear,
                ],
                center: .center,
                startRadius: 20,
                endRadius: 280
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 16) {
                Image(systemName: "music.note")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(AppTheme.chord)
                    .symbolEffect(.pulse, options: .repeating)

                ProgressView()
                    .controlSize(.small)
                    .tint(AppTheme.accent)

                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AppTheme.mist.opacity(0.92))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }
}
