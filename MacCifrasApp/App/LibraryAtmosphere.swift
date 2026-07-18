import SwiftUI

/// Soft amber depth behind home / artist glass cards.
struct LibraryAtmosphere: View {
    var body: some View {
        ZStack {
            AppTheme.canvas

            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    .init(0.0, 0.0), .init(0.5, 0.0), .init(1.0, 0.0),
                    .init(0.0, 0.5), .init(0.55, 0.45), .init(1.0, 0.5),
                    .init(0.0, 1.0), .init(0.5, 1.0), .init(1.0, 1.0),
                ],
                colors: [
                    AppTheme.mist,
                    AppTheme.bloom.opacity(0.80),
                    AppTheme.canvas,
                    AppTheme.haze.opacity(0.85),
                    AppTheme.mist.opacity(0.95),
                    AppTheme.bloom.opacity(0.55),
                    AppTheme.canvas,
                    Color(red: 0.11, green: 0.09, blue: 0.07),
                    AppTheme.haze.opacity(0.70),
                ]
            )
            .opacity(0.74)

            RadialGradient(
                colors: [
                    Color.white.opacity(0.055),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.18, y: 0.08),
                startRadius: 10,
                endRadius: 420
            )

            RadialGradient(
                colors: [
                    AppTheme.accent.opacity(0.12),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.82, y: 0.72),
                startRadius: 40,
                endRadius: 520
            )

            LinearGradient(
                colors: [
                    AppTheme.canvas.opacity(0.55),
                    Color.clear,
                    AppTheme.canvas.opacity(0.38),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}
