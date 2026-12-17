import AppKit
import MacCifrasCore

/// In-memory decode cache so artist thumbs don't flash monogram on every navigation.
@MainActor
enum ArtistImageCache {
    private static let store: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 150
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    static func image(for url: URL) -> NSImage? {
        store.object(forKey: url.absoluteString as NSString)
    }

    static func store(_ image: NSImage, for url: URL, cost: Int) {
        store.setObject(image, forKey: url.absoluteString as NSString, cost: cost)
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
            let decoded = await Task.detached(priority: .userInitiated) {
                ArtistImageDownsampler.cgImage(from: data)
            }.value
            guard let cgImage = decoded else { return nil }
            let image = NSImage(
                cgImage: cgImage,
                size: NSSize(width: cgImage.width, height: cgImage.height)
            )
            store(image, for: url, cost: cgImage.width * cgImage.height * 4)
            return image
        } catch {
            return nil
        }
    }
}
