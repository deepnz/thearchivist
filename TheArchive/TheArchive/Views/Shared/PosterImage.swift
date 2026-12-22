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
        let frame = PixelSize(filling: size, scale: displayScale)
        ZStack {
            if let image = currentImage(frame) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ArchiveTheme.posterGradient(for: title)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .task(id: cacheKey(frame)) {
            await load(frame)
        }
    }

    private func cacheKey(_ frame: PixelSize) -> String? {
        url.map { PosterImagePipeline.cacheKey(for: $0, frame: frame) }
    }

    /// The image to draw now: the one this view loaded, or failing that one
    /// already in the shared memory cache.
    private func currentImage(_ frame: PixelSize) -> UIImage? {
        guard let url else { return nil }
        if let loaded, loaded.key == cacheKey(frame) { return loaded.image }
        return PosterImagePipeline.shared.cachedImage(for: url, frame: frame)
    }

    private func load(_ frame: PixelSize) async {
        guard let url, let key = cacheKey(frame), loaded?.key != key else { return }
        if let image = await PosterImagePipeline.shared.image(for: url, frame: frame) {
            loaded = (key, image)
        }
    }
}
