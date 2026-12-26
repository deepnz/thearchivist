import XCTest
@testable import TheArchive

final class DiscoveryTests: XCTestCase {

    private func item(_ id: String, _ title: String = "Laura", year: Int = 1944, type: MediaType = .film,
                      genres: [String] = [], watched: Bool = false, holding: Holding = Holding()) -> TheArchive.LibraryItem {
        TheArchive.LibraryItem(id: id, catalogID: "MV-0001", iTunesID: id, title: title, year: year, type: type, artworkURL: "",
                               genres: genres, watched: watched, dateAdded: Date(timeIntervalSince1970: 1_700_000_000), holding: holding)
    }

    private let lynch = NamedLink(id: "Q1", name: "David Lynch")
    private let watts = NamedLink(id: "Q2", name: "Naomi Watts")

    func test_worthBuying_putsTargetsFirstThenTheBiggestDrops() {
        let low = { TitleFacts(price: 5, lowest: PricePoint(date: "2024-01-01", price: 5), highest: $0) }
        let items = [item("1", holding: Holding(isWanted: true)), item("2", holding: Holding(isWanted: true)),
                     item("3", holding: Holding(isWanted: true, targetPrice: 6)), item("4"),
                     item("5", holding: Holding(isWanted: true, targetPrice: 3))]
        let facts = ["1": low(10), "2": low(20), "3": TitleFacts(price: 6), "4": low(20), "5": low(20)]
        XCTAssertEqual(Discovery.worthBuying(items, facts: facts).map(\.id), ["3", "2", "1"])
    }

    func test_tonight_isOwnedUnwatchedAndNotTheLastOne() {
        let items = [item("1", genres: ["Crime"]), item("2", watched: true), item("3", holding: Holding(isWanted: true)),
                     item("4", genres: ["Crime"]), item("5", genres: ["Drama"])]
        let facts = ["1": TitleFacts(minutes: 88), "4": TitleFacts(minutes: 180)]
        for _ in 0..<20 {
            XCTAssertEqual(Discovery.tonight(items, facts: facts, genre: "Crime", length: nil, except: "1")?.id, "4")
        }
        XCTAssertEqual(Discovery.tonight(items, facts: facts, genre: nil, length: .short, except: nil)?.id, "1")
        XCTAssertEqual(Discovery.tonight(items, facts: facts, genre: nil, length: .short, except: "1")?.id, "1", "the only one")
        XCTAssertNil(Discovery.tonight(items, facts: facts, genre: "Western", length: nil, except: nil))
    }

    func test_people_needMoreThanOneFilm() {
        let facts = ["1": TitleFacts(directors: [lynch], cast: [watts]), "2": TitleFacts(directors: [lynch], cast: [lynch]),
                     "3": TitleFacts(cast: [watts])]
        let people = Discovery.people([item("1"), item("2"), item("3", holding: Holding(isWanted: true))], facts: facts)
        XCTAssertEqual(people, [.init(link: lynch, films: 2, isDirector: true)])
    }

    func test_matches_findPeopleAndTitles() {
        let items = [item("1", "Mulholland Drive"), item("2", "Lynch/Oz"), item("3", "Clifford")]
        let facts = ["1": TitleFacts(directors: [lynch], cast: [watts])]
        func found(_ query: String) -> [String] { Discovery.matches(query, in: items, facts: facts).map(\.id) }
        XCTAssertEqual(found("lynch"), ["2", "1"])
        XCTAssertEqual(found("naomi w"), ["1"])
        XCTAssertEqual(found("ford"), [])
        XCTAssertEqual(found("l"), [])
    }

    func test_stats_countWhatIsOwned() {
        let items = [item("1", genres: ["Drama"], watched: true, holding: Holding(pricePaid: 4, discs: [.uhd])),
                     item("2", year: 1991, type: .series, genres: ["Drama", "Crime"]), item("3", holding: Holding(isWanted: true))]
        let facts = ["1": TitleFacts(price: 10, currency: "EUR", minutes: 90, has4K: true, directors: [lynch], oscars: 2),
                     "3": TitleFacts(price: 99)]
        let stats = CollectionStats(items, facts: facts)
        XCTAssertEqual([stats.films, stats.shows, stats.wanted, stats.watched, stats.minutes, stats.oscarWinners], [1, 1, 1, 1, 90, 1])
        XCTAssertEqual(stats.value, 10)
        XCTAssertEqual(stats.priced, 1)
        XCTAssertEqual(stats.paid, 4)
        XCTAssertEqual(stats.currency, "EUR")
        XCTAssertEqual(stats.decades.map(\.name), ["1940s", "1990s"])
        XCTAssertEqual(stats.genres.first, .init(name: "Drama", count: 2))
        XCTAssertEqual(stats.formats.map(\.name), ["4K", "4K UHD disc"])
        XCTAssertTrue(stats.directors.isEmpty, "one film is no pattern")
    }
}
