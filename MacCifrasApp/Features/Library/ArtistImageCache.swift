import AppKit
import Foundation

/// In-memory decode cache so artist thumbs don't flash monogram on every navigation.
@MainActor
enum ArtistImageCache {
    private static let store = NSCache<NSString, NSImage>()

    static func image(for url: URL) -> NSImage? {
        store.object(forKey: url.absoluteString as NSString)
    }

    static func store(_ image: NSImage, for url: URL) {
        store.setObject(image, forKey: url.absoluteString as NSString)
    }

    static func image(from url: URL) async -> NSImage? {
        if let cached = image(for: url) {
            return cached
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return nil
            }
            guard let image = NSImage(data: data) else { return nil }
            store(image, for: url)
            return image
        } catch {
            return nil
        }
    }
}
