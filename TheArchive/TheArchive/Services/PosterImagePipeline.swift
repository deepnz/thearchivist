import Foundation
import ImageIO
import UIKit

/// The size of an image in pixels.
nonisolated struct PixelSize: Hashable {
    let width: Int
    let height: Int

    var longestEdge: Int { max(width, height) }

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// The pixels needed to fill `size` at `scale` without visible softening.
    /// An unset environment reports a scale of zero, which counts as one.
    init(filling size: CGSize, scale: CGFloat) {
        width = Int((size.width * max(scale, 1)).rounded(.up))
        height = Int((size.height * max(scale, 1)).rounded(.up))
    }
}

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
    /// two sizes, such as a grid card and the title page, is two entries.
    nonisolated static func cacheKey(for url: URL, frame: PixelSize) -> String {
        "\(frame.width)x\(frame.height)|\(url.absoluteString)"
    }

    /// The image already in memory, if any. Synchronous, so a view can draw a
    /// cached poster on its first frame rather than flashing its placeholder.
    func cachedImage(for url: URL, frame: PixelSize) -> UIImage? {
        memory.object(forKey: Self.cacheKey(for: url, frame: frame) as NSString)
    }

    /// Returns the image for `url` at the shape and size of `frame`, or nil if
    /// it cannot be fetched or decoded.
    ///
    /// Concurrent requests for the same image share one download. The shared
    /// work is not cancelled when a caller goes away: a poster scrolled past
    /// mid-load still lands in the cache, ready for when it scrolls back.
    func image(for url: URL, frame: PixelSize) async -> UIImage? {
        let key = Self.cacheKey(for: url, frame: frame) as NSString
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
            guard let image = PosterImagePipeline.downsample(data, maxPixelSize: frame.longestEdge) else {
                return nil
            }
            return PosterImagePipeline.reshaped(image, to: frame)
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

    /// Sets artwork of another shape on a canvas the shape of `frame`.
    ///
    /// Apple's artwork for TV is square, whatever size is asked for. Filling a
    /// 2:3 poster with it cut a third off its width, often through the show's
    /// name. Here the whole picture sits at the top, over an enlarged, darkened
    /// copy of itself, and the card's title goes in the space underneath.
    ///
    /// Drawn once, off the main thread, so a grid of TV shows costs no more to
    /// scroll than one of films.
    nonisolated static func reshaped(_ image: UIImage, to frame: PixelSize) -> UIImage {
        guard let art = image.cgImage, frame.width > 0, frame.height > 0 else { return image }
        let shape = CGFloat(art.width) / CGFloat(art.height)
        let target = CGFloat(frame.width) / CGFloat(frame.height)
        // Film posters are not all exactly 2:3. Those lose a sliver at the edge.
        guard abs(shape - target) > 0.08,
              let backdrop = enlargedBackdrop(of: art),
              let context = bitmapContext(width: frame.width, height: frame.height)
        else { return image }

        let canvas = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
        context.interpolationQuality = .high
        context.draw(backdrop, in: canvas)
        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 0.45)
        context.fill(canvas)

        let scale = min(canvas.width / CGFloat(art.width), canvas.height / CGFloat(art.height))
        let size = CGSize(width: CGFloat(art.width) * scale, height: CGFloat(art.height) * scale)
        // Core Graphics counts up from the bottom edge.
        context.draw(art, in: CGRect(x: (canvas.width - size.width) / 2, y: canvas.height - size.height,
                                     width: size.width, height: size.height))
        return context.makeImage().map { UIImage(cgImage: $0) } ?? image
    }

    /// The artwork reduced to a few pixels. Stretched back up, it is a soft wash
    /// of the picture's colours, with none of the cost of a live blur.
    private nonisolated static func enlargedBackdrop(of art: CGImage) -> CGImage? {
        guard let context = bitmapContext(width: 6, height: 9) else { return nil }
        context.interpolationQuality = .high
        context.draw(art, in: CGRect(x: 0, y: 0, width: 6, height: 9))
        return context.makeImage()
    }

    private nonisolated static func bitmapContext(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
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
