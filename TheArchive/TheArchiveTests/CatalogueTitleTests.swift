import XCTest
@testable import TheArchive

final class CatalogueTitleTests: XCTestCase {

    private func parts(_ title: String, _ type: MediaType = .series) -> [String?] {
        let parts = SeasonTitle(title, type: type)
        return [parts.show, parts.season]
    }

    func test_season_isTakenOffTheEndOfTheTitle() {
        XCTAssertEqual(parts("Batman Beyond, Season 3"), ["Batman Beyond", "Season 3"])
        XCTAssertEqual(parts("The Office (U.S.), Season 3"), ["The Office (U.S.)", "Season 3"])
        XCTAssertEqual(parts("Attack on Titan, Season 4, Pt. 2"), ["Attack on Titan", "Season 4, Pt. 2"])
        XCTAssertEqual(parts("Planet Earth, Series 1"), ["Planet Earth", "Series 1"])
        XCTAssertEqual(parts("Batman: The Animated Series, Vol. 1"), ["Batman: The Animated Series", "Vol. 1"])
        XCTAssertEqual(parts("Lost: Season 2"), ["Lost", "Season 2"])
        XCTAssertEqual(parts("MasterChef Season 3"), ["MasterChef", "Season 3"])
        XCTAssertEqual(parts("Friends, The Complete Series"), ["Friends", "The Complete Series"])
    }

    func test_season_leavesOtherTitlesAlone() {
        XCTAssertEqual(parts("Twin Peaks"), ["Twin Peaks", nil])
        XCTAssertEqual(parts("World Series 2016"), ["World Series 2016", nil])
        XCTAssertEqual(parts("Season 3"), ["Season 3", nil])
        XCTAssertEqual(parts("Open Season 2", .film), ["Open Season 2", nil])
    }

    /// The year in brackets is not a part number.
    func test_seasonOrder() {
        let titles = ["Show, Season 1 (2019)", "Show, Season 2, Pt. 1", "Show, Season 2, Pt. 2", "Show, Season 10"]
        let order = titles.compactMap { SeasonTitle($0, type: .series).order }
        XCTAssertEqual(order, order.sorted())
        XCTAssertEqual(order.count, 4)
    }

    /// One order everywhere: what it is, then when it came out.
    func test_metadata() {
        XCTAssertEqual(iTunesResult.sample(year: 1957).metadata, "FILM · 1957")
        XCTAssertEqual(iTunesResult.sample(title: "Batman, Season 3", year: 1967, type: .series).metadata,
                       "SEASON 3 · 1967")
        XCTAssertEqual(iTunesResult.sample(title: "Batman", year: 1966, type: .series).metadata, "TV SHOW · 1966")
        XCTAssertEqual(iTunesResult.sample(year: 0).metadata, "FILM")
        XCTAssertEqual(iTunesResult.sample(title: "Friends, The Complete Series", year: 2019, type: .series).metadata,
                       "COMPLETE SERIES")
    }

    func test_length() {
        func film(_ minutes: Int?) -> String? {
            var title = iTunesResult.sample()
            title.minutes = minutes
            return title.length
        }
        XCTAssertEqual(film(126), "2 h 6 min")
        XCTAssertEqual(film(120), "2 h")
        XCTAssertEqual(film(45), "45 min")
        XCTAssertNil(film(nil))
        var season = iTunesResult.sample(type: .series)
        season.episodes = 10
        XCTAssertEqual(season.length, "10 episodes")
    }
}
