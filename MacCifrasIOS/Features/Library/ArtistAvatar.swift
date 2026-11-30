import MacCifrasCore
import SwiftUI
import UIKit

struct ArtistAvatar: View {
    let name: String
    var imageURL: URL?
    var size: CGFloat = 40
    /// Square artwork, as in a track list. The default mark stays a soft squircle.
    var asCover: Bool = false

    @State private var loadedImage: UIImage?

    private var resolvedURL: URL? {
        imageURL.map(ArtistArtwork.iconURL(from:))
    }

    private var displayImage: UIImage? {
        if let loadedImage { return loadedImage }
        if let resolvedURL { return ArtistImageCache.image(for: resolvedURL) }
        return nil
    }

    var body: some View {
        Group {
            if let displayImage {
                Image(uiImage: displayImage)
                    .resizable()
                    .scaledToFill()
            } else {
                monogram
                    .opacity(resolvedURL == nil ? 1 : 0.55)
            }
        }
        .frame(width: size, height: size)
        .clipShape(clipShape)
        .overlay {
            clipShape.stroke(Color.white.opacity(asCover ? 0.06 : 0.08), lineWidth: 0.5)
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
            if asCover {
                Color(white: 0.16)
            } else {
                LinearGradient(
                    colors: [
                        AppTheme.mist,
                        AppTheme.bloom.opacity(0.85),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            Text(initials)
                .font(.system(size: size * 0.36, weight: .semibold, design: .rounded))
                .foregroundStyle(asCover ? Color.white.opacity(0.85) : AppTheme.accent.opacity(0.92))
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

    private var clipShape: AnyShape {
        if asCover {
            AnyShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            AnyShape(avatarShape)
        }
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
