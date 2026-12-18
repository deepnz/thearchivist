import SwiftUI
import UIKit

/// Poster artwork drawn at a fixed size, with the title's gradient standing in
/// until the image arrives or when there is none.
///
/// Images come from `PosterImagePipeline`, so a poster already in memory draws
/// on the view's first frame. That matters in the lazy grids, which rebuild a
/// cell every time it scrolls back into view.
struct PosterImage: View {
    let url: URL?
    let title: String
    let size: CGSize

    @Environment(\.displayScale) private var displayScale

    /// The loaded image, tagged with the cache key it was loaded for, so a view
    /// given a different URL never shows the previous title's artwork.
    @State private var loaded: (key: String, image: UIImage)? = nil

    init(artworkURL: String, title: String, size: CGSize) {
        self.url = URL(string: artworkURL)
        self.title = title
        self.size = size
    }

    var body: some View {
        let maxPixelSize = PosterImagePipeline.maxPixelSize(for: size, scale: displayScale)
        ZStack {
            if let image = currentImage(maxPixelSize: maxPixelSize) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ArchiveTheme.posterGradient(for: title)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .task(id: cacheKey(maxPixelSize: maxPixelSize)) {
            await load(maxPixelSize: maxPixelSize)
        }
    }

    private func cacheKey(maxPixelSize: Int) -> String? {
        url.map { PosterImagePipeline.cacheKey(for: $0, maxPixelSize: maxPixelSize) }
    }

    /// The image to draw now: the one this view loaded, or failing that one
    /// already in the shared memory cache.
    private func currentImage(maxPixelSize: Int) -> UIImage? {
        guard let url else { return nil }
        if let loaded, loaded.key == cacheKey(maxPixelSize: maxPixelSize) { return loaded.image }
        return PosterImagePipeline.shared.cachedImage(for: url, maxPixelSize: maxPixelSize)
    }

    private func load(maxPixelSize: Int) async {
        guard let url, let key = cacheKey(maxPixelSize: maxPixelSize), loaded?.key != key else { return }
        if let image = await PosterImagePipeline.shared.image(for: url, maxPixelSize: maxPixelSize) {
            loaded = (key, image)
        }
    }
}
