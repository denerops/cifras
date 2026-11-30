import SwiftUI

struct LibraryAtmosphere: View {
    /// Spotify library canvas, #121212.
    static let screen = Color(red: 0.071, green: 0.071, blue: 0.071)

    var body: some View {
        Self.screen.ignoresSafeArea()
    }
}
