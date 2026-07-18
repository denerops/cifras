import SwiftUI

/// Quiet near-black base for window chrome and the cifra reader.
struct AmbientBackground: View {
    var body: some View {
        ZStack {
            AppTheme.canvas

            LinearGradient(
                colors: [
                    AppTheme.mist.opacity(0.55),
                    AppTheme.canvas,
                    Color.black.opacity(0.45),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    AppTheme.bloom.opacity(0.35),
                    Color.clear,
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }
}
