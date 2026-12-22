import XCTest
import UIKit
@testable import TheArchive

final class PosterImagePipelineTests: XCTestCase {

    /// PNG data for a solid image of the given pixel size.
    private func imageData(width: Int, height: Int) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height),
                                               format: format)
        return renderer.pngData { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    // MARK: - Downsampling

    /// The point of the pipeline: a 600x900 poster drawn at 220x330 on a 2x
    /// screen is decoded at 440x660, not at full size.
    func test_downsample_shrinksToTheLongestEdge() throws {
        let data = imageData(width: 600, height: 900)
        let image = try XCTUnwrap(PosterImagePipeline.downsample(data, maxPixelSize: 660))
        let cgImage = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(cgImage.height, 660)
        XCTAssertEqual(cgImage.width, 440)
    }

    func test_downsample_neverUpscales() throws {
        let data = imageData(width: 600, height: 900)
        let image = try XCTUnwrap(PosterImagePipeline.downsample(data, maxPixelSize: 2000))
        XCTAssertEqual(image.cgImage?.width, 600)
        XCTAssertEqual(image.cgImage?.height, 900)
    }

    func test_downsample_rejectsDataThatIsNotAnImage() {
        XCTAssertNil(PosterImagePipeline.downsample(Data("<html>404</html>".utf8), maxPixelSize: 660))
        XCTAssertNil(PosterImagePipeline.downsample(Data(), maxPixelSize: 660))
    }

    func test_downsample_rejectsZeroSize() {
        XCTAssertNil(PosterImagePipeline.downsample(imageData(width: 10, height: 10), maxPixelSize: 0))
    }

    // MARK: - Shape

    /// TV artwork is square. The whole picture has to be there, at the top.
    func test_reshaped_fitsSquareArtworkOnAPoster() throws {
        let square = try XCTUnwrap(PosterImagePipeline.downsample(imageData(width: 600, height: 600), maxPixelSize: 660))
        let poster = PosterImagePipeline.reshaped(square, to: PixelSize(width: 440, height: 660))
        XCTAssertEqual(poster.cgImage?.width, 440)
        XCTAssertEqual(poster.cgImage?.height, 660)
        XCTAssertGreaterThan(try brightness(of: poster, atRow: 200), try brightness(of: poster, atRow: 600),
                             "the picture above, its darkened copy below")
    }

    func test_reshaped_leavesPostersAlone() throws {
        let poster = try XCTUnwrap(PosterImagePipeline.downsample(imageData(width: 600, height: 900), maxPixelSize: 660))
        XCTAssertIdentical(PosterImagePipeline.reshaped(poster, to: PixelSize(width: 440, height: 660)), poster)
        // The title page shows TV artwork in its own shape.
        let square = try XCTUnwrap(PosterImagePipeline.downsample(imageData(width: 600, height: 600), maxPixelSize: 700))
        XCTAssertIdentical(PosterImagePipeline.reshaped(square, to: PixelSize(width: 700, height: 700)), square)
    }

    /// The red value halfway across one row of an image, from the top.
    private func brightness(of image: UIImage, atRow row: Int) throws -> Int {
        let cgImage = try XCTUnwrap(image.cgImage)
        let bytes = try XCTUnwrap(cgImage.dataProvider?.data as Data?)
        return Int(bytes[row * cgImage.bytesPerRow + (cgImage.width / 2) * cgImage.bitsPerPixel / 8])
    }

    // MARK: - Sizing and keys

    func test_pixelSize_fillsTheFrameAtScale() {
        XCTAssertEqual(PixelSize(filling: CGSize(width: 220, height: 330), scale: 2), PixelSize(width: 440, height: 660))
        XCTAssertEqual(PixelSize(filling: CGSize(width: 220, height: 330), scale: 1), PixelSize(width: 220, height: 330))
        XCTAssertEqual(PixelSize(filling: CGSize(width: 350, height: 525), scale: 2).longestEdge, 1050)
    }

    /// A scale of zero is what an unset environment would report; it must not
    /// produce a zero-sized decode.
    func test_pixelSize_treatsScaleBelowOneAsOne() {
        XCTAssertEqual(PixelSize(filling: CGSize(width: 220, height: 330), scale: 0), PixelSize(width: 220, height: 330))
    }

    /// The grid card and the title page draw the same artwork at different
    /// sizes, so they must not share a cache entry.
    func test_cacheKey_distinguishesSizes() throws {
        let url = try XCTUnwrap(URL(string: "https://is1-ssl.mzstatic.com/image/thumb/a/600x900bb.jpg"))
        let card = PixelSize(width: 440, height: 660)
        XCTAssertNotEqual(PosterImagePipeline.cacheKey(for: url, frame: card),
                          PosterImagePipeline.cacheKey(for: url, frame: PixelSize(width: 700, height: 1050)))
        XCTAssertEqual(PosterImagePipeline.cacheKey(for: url, frame: card),
                       PosterImagePipeline.cacheKey(for: url, frame: card))
    }

    func test_decodedCost_isTheBitmapSize() throws {
        let image = try XCTUnwrap(PosterImagePipeline.downsample(imageData(width: 600, height: 900),
                                                                 maxPixelSize: 660))
        let cgImage = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(PosterImagePipeline.decodedCost(of: image), cgImage.bytesPerRow * cgImage.height)
        XCTAssertGreaterThanOrEqual(PosterImagePipeline.decodedCost(of: image), 440 * 660 * 4)
    }
}
