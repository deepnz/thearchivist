import XCTest
@testable import TheArchive

final class iTunesResultTests: XCTestCase {

    func test_year_readsTheYearAsWritten() {
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: "2010-07-16T07:00:00Z"), 2010)
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: "1954-04-26"), 1954)
    }

    /// The old parse converted to the device's time zone, which put a release
    /// at midnight UTC on 1 January into the previous year in the Americas.
    func test_year_ignoresTheDeviceTimeZone() {
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: "2000-01-01T00:00:00Z"), 2000)
    }

    func test_year_isZeroWithoutAUsableDate() {
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: ""), 0)
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: "199"), 0)
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: "TBA"), 0)
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: "+123-01-01"), 0)
        XCTAssertEqual(iTunesResult.year(fromReleaseDate: "١٩٩٧-01-01"), 0)
    }

    func test_decode_setsYearFromReleaseDate() throws {
        let json = """
        {"resultCount":1,"results":[
          {"wrapperType":"track","kind":"feature-movie","trackId":1,
           "trackName":"Millennium","releaseDate":"2000-01-01T00:00:00Z",
           "artworkUrl100":"https://example.com/100x100bb.jpg"}
        ]}
        """
        let results = try iTunesLookupService.parse(Data(json.utf8))
        XCTAssertEqual(results.first?.year, 2000)
    }
}
