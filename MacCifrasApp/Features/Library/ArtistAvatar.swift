import SwiftUI
import MacCifrasCore

/// Cifra Club–style artist thumb: rounded with one sharper bottom-trailing corner.
struct ArtistAvatar: View {
    let name: String
    var imageURL: URL?
    var size: CGFloat = 40

    @State private var loadedImage: NSImage?

    private var resolvedURL: URL? {
        imageURL.map(ArtistArtwork.iconURL(from:))
    }

    /// Prefer state, then sync memory cache — avoids one-frame monogram flash on remount.
    private var displayImage: NSImage? {
        if let loadedImage { return loadedImage }
        if let resolvedURL { return ArtistImageCache.image(for: resolvedURL) }
        return nil
    }

    var body: some View {
        Group {
            if let displayImage {
                Image(nsImage: displayImage)
                    .resizable()
                    .scaledToFill()
            } else {
                monogram
                    .opacity(resolvedURL == nil ? 1 : 0.55)
            }
        }
        .frame(width: size, height: size)
        .clipShape(avatarShape)
        .overlay {
            avatarShape.stroke(Color.white.opacity(0.08), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
        .task(id: resolvedURL?.absoluteString) {
            guard let resolvedURL else {
                loadedImage = nil
                return
            }
            if let cached = ArtistImageCache.image(for: resolvedURL) {
                loadedImage = cached
                return
            }
            loadedImage = await ArtistImageCache.image(from: resolvedURL)
        }
    }

    private var monogram: some View {
        ZStack {
            LinearGradient(
                colors: [
                    AppTheme.mist,
                    AppTheme.bloom.opacity(0.85),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(initials)
                .font(.system(size: size * 0.36, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.accent.opacity(0.92))
        }
    }

    private var initials: String {
        let parts = name
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
            .filter { !$0.isEmpty }
        if parts.count >= 2 {
            return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }

    private var avatarShape: UnevenRoundedRectangle {
        let soft = size * 0.46
        let sharp = size * 0.14
        return UnevenRoundedRectangle(
            topLeadingRadius: soft,
            bottomLeadingRadius: soft,
            bottomTrailingRadius: sharp,
            topTrailingRadius: soft,
            style: .continuous
        )
    }
}
