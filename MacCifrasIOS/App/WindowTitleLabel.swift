import SwiftUI

/// Inline nav title: muted clickable artist · bright song name (same as Mac).
struct WindowTitleLabel: View {
    let title: String
    var artistName: String? = nil
    var onArtistTap: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            if let artistName {
                if let onArtistTap {
                    Button(action: onArtistTap) {
                        Text(artistName)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Ver músicas de \(artistName)")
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
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}
