import XCTest
@testable import TheArchive

final class SearchRankingTests: XCTestCase {

    private func candidate(_ title: String, _ id: String,
                           _ type: MediaType = .film) -> CheapChartsService.Candidate {
        .init(storeID: id, title: title, year: nil, type: type)
    }

    private func rank(_ candidates: CheapChartsService.Candidate..., for query: String) -> [String] {
        SearchRanking.rank(candidates, for: query).map(\.storeID)
    }

    /// CheapCharts matches on individual words, so an exact title can arrive
    /// below unrelated ones.
    func test_rank_putsExactTitleFirst() {
        XCTAssertEqual(rank(candidate("Beyond Paradise", "1"),
                            candidate("Beyond the Bolex", "2"),
                            candidate("Batman Beyond", "3"),
                            for: "batman beyond").first, "3")
    }

    func test_rank_prefersSeasonsOfTheSearchedShow() {
        XCTAssertEqual(rank(candidate("The Game of Love", "9", .series),
                            candidate("Game of Thrones, Season 1", "1", .series),
                            candidate("Game of Thrones, Season 2", "2", .series),
                            for: "game of thrones"), ["1", "2", "9"])
    }

    /// Loose matches stay reachable rather than being filtered away, so a
    /// half-remembered title still shows something.
    func test_rank_keepsLooseMatches() {
        XCTAssertEqual(rank(candidate("Great White Highway", "1"),
                            candidate("The White Lotus, Season 1", "2", .series),
                            for: "white lotus"), ["2", "1"])
    }

    func test_rank_ignoresPunctuationCaseAndAccents() {
        XCTAssertEqual(rank(candidate("Unrelated", "1"),
                            candidate("Spider-Man: No Way Home", "2"),
                            for: "spiderman no way home").first, "2")
        XCTAssertEqual(rank(candidate("Melies", "1"), candidate("Amélie", "2"), for: "amelie").first, "2")
        XCTAssertEqual(rank(candidate("Furious", "1"), candidate("Fast & Furious", "2"),
                            for: "fast and furious").first, "2")
    }

    /// Season 10 must not sort between 1 and 2, and a complete-series set has
    /// no number to sort by.
    func test_rank_putsSeasonsInOrder() {
        XCTAssertEqual(rank(candidate("Show, The Complete Series", "all", .series),
                            candidate("Show, Season 10", "10", .series),
                            candidate("Show, Season 2, Pt. 2", "2b", .series),
                            candidate("Show, Season 2, Pt. 1", "2a", .series),
                            candidate("Show, Season 1", "1", .series),
                            for: "show"), ["1", "2a", "2b", "10", "all"])
    }

    /// Two shows that match equally well used to be shuffled together: season 1
    /// of each, then season 2 of each.
    func test_rank_keepsTheSeasonsOfAShowTogether() {
        XCTAssertEqual(rank(candidate("Star Wars: Rebels, Season 2", "r2", .series),
                            candidate("Star Wars: Andor, Season 1", "a1", .series),
                            candidate("Star Wars: Rebels, Season 1", "r1", .series),
                            candidate("Star Wars: Andor, Season 2", "a2", .series),
                            for: "star wars"), ["r1", "r2", "a1", "a2"])
    }

    /// "The Office" for "office", and "Batman" ahead of "The Batman" for "batman".
    func test_rank_looksPastALeadingArticle() {
        XCTAssertEqual(rank(candidate("Office Space", "1"),
                            candidate("The Office, Season 1", "2", .series),
                            for: "office"), ["2", "1"])
        XCTAssertEqual(rank(candidate("The Batman", "1"), candidate("Batman", "2"),
                            candidate("Batman Begins", "3"), for: "batman"), ["2", "1", "3"])
    }

    /// Whole words come before longer words that begin the same way.
    func test_rank_prefersWholeWords() {
        XCTAssertEqual(rank(candidate("Upgrade", "1"), candidate("Up in the Air", "2"),
                            candidate("Up", "3"), for: "up"), ["3", "2", "1"])
    }

    func test_match_judgesASeasonByItsShow() {
        XCTAssertEqual(SearchRanking.match(candidate("The Office, Season 3", "1", .series), "the office"), .exact)
        XCTAssertEqual(SearchRanking.match(candidate("The Office", "1"), "the off"), .startsWith)
        XCTAssertEqual(SearchRanking.match(candidate("Officer Down", "1"), "the office"), .startsWith)
    }

    /// A single article is a title too, not something to strip down to nothing.
    func test_match_handlesAnArticleAlone() {
        XCTAssertEqual(SearchRanking.match(candidate("Laura", "1"), "the"), .loose)
        XCTAssertEqual(SearchRanking.match(candidate("The Thing", "1"), "the"), .startsWithWords)
    }
}
