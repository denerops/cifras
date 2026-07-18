import Foundation

/// Cifra Club artist photos live on the Letras CDN under `/letras/{WxH}/fotos/...`.
public enum ArtistArtwork {
    /// Prefer a square size suitable for list avatars.
    public static func iconURL(from url: URL) -> URL {
        resized(url, size: "162x162")
    }

    /// Larger square for artist-page covers.
    public static func coverURL(from url: URL) -> URL {
        resized(url, size: "500x500")
    }

    private static func resized(_ url: URL, size: String) -> URL {
        let absolute = url.absoluteString
        guard let regex = try? NSRegularExpression(pattern: #"/letras/\d+x\d+/"#) else {
            return url
        }
        let range = NSRange(absolute.startIndex..<absolute.endIndex, in: absolute)
        let replaced = regex.stringByReplacingMatches(
            in: absolute,
            range: range,
            withTemplate: "/letras/\(size)/"
        )
        return URL(string: replaced) ?? url
    }
}
