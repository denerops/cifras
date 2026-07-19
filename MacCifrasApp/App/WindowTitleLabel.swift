import SwiftUI

/// Centered window title: clickable artist + song name, no chrome background.
struct WindowTitleLabel: View {
    let title: String
    var artistName: String? = nil
    var onArtistTap: (() -> Void)? = nil

    @State private var isArtistHovered = false

    var body: some View {
        HStack(spacing: 8) {
            if let artistName {
                if let onArtistTap {
                    Button(action: onArtistTap) {
                        Text(artistName)
                            .font(.headline)
                            .foregroundStyle(isArtistHovered ? AppTheme.accent : Color.secondary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .onHover { isArtistHovered = $0 }
                    .animation(.easeOut(duration: 0.12), value: isArtistHovered)
                    .help("Ver músicas de \(artistName)")
                } else {
                    Text(artistName)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text("·")
                    .font(.headline)
                    .foregroundStyle(.tertiary)
            }

            Text(title)
                .font(.headline)
                .lineLimit(1)
        }
        .frame(maxWidth: 520)
    }
}
