import SwiftUI

/// Soft atmospheric backdrop shared by the whole window, including the title bar.
struct AmbientBackground: View {
    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.12, blue: 0.18)

            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    .init(0, 0), .init(0.5, 0), .init(1, 0),
                    .init(0, 0.5), .init(0.5, 0.5), .init(1, 0.5),
                    .init(0, 1), .init(0.5, 1), .init(1, 1),
                ],
                colors: [
                    Color(red: 0.10, green: 0.12, blue: 0.18),
                    Color(red: 0.14, green: 0.18, blue: 0.28),
                    Color(red: 0.12, green: 0.16, blue: 0.24),
                    Color(red: 0.16, green: 0.14, blue: 0.22),
                    Color(red: 0.20, green: 0.22, blue: 0.32),
                    Color(red: 0.12, green: 0.20, blue: 0.26),
                    Color(red: 0.08, green: 0.10, blue: 0.16),
                    Color(red: 0.14, green: 0.12, blue: 0.20),
                    Color(red: 0.10, green: 0.14, blue: 0.22),
                ]
            )
            .opacity(0.85)

            RadialGradient(
                colors: [
                    Color.white.opacity(0.10),
                    Color.clear,
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }
}
