import SwiftUI

/// Flat library canvas, same as iOS (#121212).
struct LibraryAtmosphere: View {
    static let screen = Color(red: 0.071, green: 0.071, blue: 0.071)

    var body: some View {
        Self.screen.ignoresSafeArea()
    }
}
