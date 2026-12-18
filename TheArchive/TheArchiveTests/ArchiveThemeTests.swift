import XCTest
@testable import TheArchive

final class ArchiveThemeTests: XCTestCase {

    // MARK: - Poster gradient

    /// Pinned values. `String.hashValue` is seeded per launch, so a title's
    /// placeholder used to change colour every launch; these would fail if a
    /// randomised hash crept back in.
    func test_posterGradientIndex_isStableAcrossLaunches() {
        XCTAssertEqual(ArchiveTheme.posterGradientIndex(for: "Inception", count: 8), 4)
        XCTAssertEqual(ArchiveTheme.posterGradientIndex(for: "Good Will Hunting", count: 8), 7)
        XCTAssertEqual(ArchiveTheme.posterGradientIndex(for: "Amélie", count: 8), 3)
        XCTAssertEqual(ArchiveTheme.posterGradientIndex(for: "", count: 8), 5)
    }

    func test_posterGradientIndex_staysInRange() {
        for title in ["", "A", "Spirited Away", "Game of Thrones, Season 1", String(repeating: "x", count: 500)] {
            let index = ArchiveTheme.posterGradientIndex(for: title, count: 8)
            XCTAssertTrue((0..<8).contains(index), "\(title) gave \(index)")
        }
    }

    /// A placeholder grid should not be one colour: a spread of titles has to
    /// reach most of the palette.
    func test_posterGradientIndex_spreadsAcrossThePalette() {
        let titles = (1...64).map { "Title \($0)" }
        let used = Set(titles.map { ArchiveTheme.posterGradientIndex(for: $0, count: 8) })
        XCTAssertGreaterThanOrEqual(used.count, 6)
    }

    // MARK: - Grain

    func test_grainPixels_areDeterministic() {
        XCTAssertEqual(GrainTexture.pixels(columns: 64, rows: 36),
                       GrainTexture.pixels(columns: 64, rows: 36))
    }

    /// About 45% of cells are lit (generator values above 0.55), each premultiplied
    /// white between 10% and 37% opacity, matching the Canvas it replaced.
    func test_grainPixels_matchTheOriginalDistribution() {
        let columns = 96, rows = 54
        let bytes = GrainTexture.pixels(columns: columns, rows: rows)
        XCTAssertEqual(bytes.count, columns * rows * 4)

        var lit = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let pixel = bytes[i..<(i + 4)]
            XCTAssertTrue(pixel.allSatisfy { $0 == pixel.first }, "pixel \(i / 4) is not premultiplied white")
            guard let alpha = pixel.last, alpha > 0 else { continue }
            lit += 1
            XCTAssertTrue((26...94).contains(alpha), "alpha \(alpha) outside 10%-37%")
        }
        let fraction = Double(lit) / Double(columns * rows)
        XCTAssertEqual(fraction, 0.45, accuracy: 0.03)
    }

    func test_grainImage_hasOnePixelPerCell() throws {
        let image = try XCTUnwrap(GrainTexture.makeImage(columns: 960, rows: 540))
        XCTAssertEqual(image.width, 960)
        XCTAssertEqual(image.height, 540)
        XCTAssertNil(GrainTexture.makeImage(columns: 0, rows: 540))
    }
}
