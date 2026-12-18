import Foundation
import ImageIO
import UIKit

/// Loads poster artwork, downsamples it to the size it is drawn at, and keeps
/// the result in memory so a poster that scrolls back into view appears at
/// once.
///
/// This replaces `AsyncImage`, which keeps nothing between appearances. A
/// `LazyVGrid` destroys cells as they leave the screen, so every poster
/// scrolled past and back was requested and decoded again, flashing its
/// placeholder gradient while it did. `AsyncImage` also decodes the full 600x900
/// artwork for a 220x330 card.
///
/// There are two cache layers:
/// - Memory: decoded, downsampled images, keyed by URL and pixel size. Bounded
///   by decoded byte cost and emptied by the system under memory pressure.
/// - Disk: the raw artwork responses, in a `URLCache` under Caches. Artwork
///   URLs are content-addressed, so a cached response never goes stale and is
///   used without revalidating. Posters therefore also load while offline.
@MainActor
final class PosterImagePipeline {

    static let shared = PosterImagePipeline()

    /// Upper bound on decoded bytes held in memory. A 220x330 card at 2x is
    /// about 1.2 MB decoded, so this holds well over a hundred of them.
    nonisolated static let memoryCostLimit = 160 * 1024 * 1024

    nonisolated static let diskCapacity = 150 * 1024 * 1024

    private let memory = NSCache<NSString, UIImage>()
    private var inFlight: [NSString: Task<UIImage?, Never>] = [:]
    private let session: URLSession

    init(session: URLSession = PosterImagePipeline.makeSession()) {
        self.session = session
        memory.totalCostLimit = Self.memoryCostLimit
    }

    /// The cache key for one URL at one decoded size. The same artwork drawn at
    /// two sizes, such as a grid card and the detail screen, is two entries.
    nonisolated static func cacheKey(for url: URL, maxPixelSize: Int) -> String {
        "\(maxPixelSize)|\(url.absoluteString)"
    }

    /// The longest edge, in pixels, an image needs to fill `pointSize` at
    /// `scale` without visible softening.
    nonisolated static func maxPixelSize(for pointSize: CGSize, scale: CGFloat) -> Int {
        Int((max(pointSize.width, pointSize.height) * max(scale, 1)).rounded(.up))
    }

    /// The image already in memory, if any. Synchronous, so a view can draw a
    /// cached poster on its first frame rather than flashing its placeholder.
    func cachedImage(for url: URL, maxPixelSize: Int) -> UIImage? {
        memory.object(forKey: Self.cacheKey(for: url, maxPixelSize: maxPixelSize) as NSString)
    }

    /// Returns the image for `url` decoded to at most `maxPixelSize` on its
    /// longest edge, or nil if it cannot be fetched or decoded.
    ///
    /// Concurrent requests for the same image share one download. The shared
    /// work is not cancelled when a caller goes away: a poster scrolled past
    /// mid-load still lands in the cache, ready for when it scrolls back.
    func image(for url: URL, maxPixelSize: Int) async -> UIImage? {
        let key = Self.cacheKey(for: url, maxPixelSize: maxPixelSize) as NSString
        if let cached = memory.object(forKey: key) { return cached }
        if let pending = inFlight[key] { return await pending.value }

        let session = self.session
        // Detached so the download and decode stay off the main actor.
        let task = Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let result = try? await session.data(from: url) else { return nil }
            let (data, response) = result
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return nil
            }
            return PosterImagePipeline.downsample(data, maxPixelSize: maxPixelSize)
        }
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil

        if let image {
            memory.setObject(image, forKey: key, cost: Self.decodedCost(of: image))
        }
        return image
    }

    // MARK: - Decoding

    /// Decodes `data` straight to a thumbnail no larger than `maxPixelSize`.
    ///
    /// ImageIO decodes at the reduced size, so the full-size bitmap is never
    /// allocated. The decode also happens here, off the main thread, rather
    /// than lazily on the first draw.
    nonisolated static func downsample(_ data: Data, maxPixelSize: Int) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard maxPixelSize > 0,
              let source = CGImageSourceCreateWithData(data as CFData, sourceOptions)
        else { return nil }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    nonisolated static func decodedCost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }

    // MARK: - Session

    nonisolated static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        let directory = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("PosterArtwork", isDirectory: true)
        // Memory capacity is zero because the decoded images above are the
        // in-memory layer; holding the compressed bytes too would double up.
        configuration.urlCache = URLCache(memoryCapacity: 0,
                                          diskCapacity: diskCapacity,
                                          directory: directory)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: configuration)
    }
}
