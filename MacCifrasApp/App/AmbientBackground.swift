import SwiftUI

/// Quiet near-black base with soft specular depth so Liquid Glass can catch light.
struct AmbientBackground: View {
    var body: some View {
        ZStack {
            AppTheme.canvas

            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    .init(0.0, 0.0), .init(0.55, 0.0), .init(1.0, 0.0),
                    .init(0.0, 0.5), .init(0.48, 0.52), .init(1.0, 0.48),
                    .init(0.0, 1.0), .init(0.5, 1.0), .init(1.0, 1.0),
                ],
                colors: [
                    AppTheme.mist.opacity(0.95),
                    AppTheme.bloom.opacity(0.55),
                    AppTheme.canvas,
                    AppTheme.haze.opacity(0.70),
                    AppTheme.mist.opacity(0.55),
                    AppTheme.bloom.opacity(0.35),
                    AppTheme.canvas,
                    Color(red: 0.04, green: 0.04, blue: 0.04),
                    AppTheme.haze.opacity(0.50),
                ]
            )
            .opacity(0.55)

            LinearGradient(
                colors: [
                    AppTheme.mist.opacity(0.35),
                    AppTheme.canvas.opacity(0.2),
                    Color.black.opacity(0.35),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    Color.white.opacity(0.055),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.22, y: 0.06),
                startRadius: 8,
                endRadius: 380
            )

            RadialGradient(
                colors: [
                    AppTheme.accent.opacity(0.06),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.88, y: 0.78),
                startRadius: 30,
                endRadius: 480
            )
        }
        .ignoresSafeArea()
        // Rasterize the static atmosphere once — cheap to composite while the split view animates.
        .drawingGroup()
    }
}
