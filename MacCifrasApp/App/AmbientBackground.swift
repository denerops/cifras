import SwiftUI

/// Quiet espresso base for window chrome and the cifra reader.
struct AmbientBackground: View {
    var body: some View {
        ZStack {
            AppTheme.canvas

            LinearGradient(
                colors: [
                    AppTheme.mist.opacity(0.40),
                    AppTheme.canvas,
                    Color.black.opacity(0.28),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    AppTheme.bloom.opacity(0.22),
                    Color.clear,
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 500
            )
        }
        .ignoresSafeArea()
    }
}
