import CoreGraphics
import Foundation
import ImageIO

/// Decodes a network photo already sized for avatars and blurred covers.
public enum ArtistImageDownsampler: Sendable {
    /// Longest side of list thumbs (162) and artist covers (500).
    public static let maxPixel = 500

    public static func cgImage(from data: Data, maxPixel: Int = maxPixel) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return nil
        }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixel),
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}
