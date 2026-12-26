import XCTest
@testable import TheArchive

@MainActor
final class SearchViewModelTests: XCTestCase {

    private let clock = TestClock()
    private let search = FakeSearch()
    private lazy var vm = makeViewModel(search.services)

    private func makeViewModel(_ services: TitleSearch) -> SearchViewModel {
        SearchViewModel(services: services, now: { [clock] in clock.now },
                        sleep: { [clock] in try await clock.sleep($0) })
    }

    private func type(_ text: String) async {
        vm.textChanged(to: text)
        await settle()
    }

    private var rows: [[String]] {
        guard case .results(let results) = vm.phase else { return [] }
        return results.rows.map { $0.titles.map(\.id) }
    }

    // MARK: - Typing

    func test_typing_searchesOnceItPauses() async {
        search.answer = { [search] _, _, _ in search.page([("1", "Laura", .film)]) }
        for text in ["l", "la", "lau", "laur", "laura"] { await type(text) }
        XCTAssertEqual(search.searches, [])
        XCTAssertEqual(vm.phase, .searching)

        await clock.advance(by: 0.6)
        XCTAssertEqual(search.searches, ["laura"])
        XCTAssertEqual(rows, [["1"]])
        XCTAssertFalse(vm.isSearching)
    }

    func test_searchKey_searchesAtOnce() async {
        await type("laura")
        vm.searchNow()
        await settle()
        XCTAssertEqual(search.searches, ["laura"])
    }

    /// Pressing Search while the answer is on its way, or adding a space, must
    /// not send the same search again.
    func test_sameText_isSentOnce() async {
        await type("laura")
        await type("laura ")
        await clock.advance(by: 0.6)
        vm.searchNow()
        await type(" Laura")
        await clock.advance(by: 5)
        XCTAssertEqual(search.searches, ["laura"])
    }

    /// Results stay up while the next search runs, and an earlier answer comes
    /// back without asking again.
    func test_deletingALetter_bringsBackTheEarlierAnswer() async {
        search.answer = { [search] query, _, _ in search.page([(query, query, .film)]) }
        await type("gild")
        await clock.advance(by: 1)
        await type("gilda")
        XCTAssertEqual(rows, [["gild"]])
        XCTAssertTrue(vm.isSearching)
        await clock.advance(by: 1)
        XCTAssertEqual(rows, [["gilda"]])
        await type("gild")
        XCTAssertEqual(rows, [["gild"]])
        XCTAssertEqual(search.searches, ["gild", "gilda"])
    }

    func test_clearingTheField_returnsToTheStart() async {
        search.answer = { [search] _, _, _ in search.page([("1", "Laura", .film)]) }
        await type("laura")
        await clock.advance(by: 1)
        await type("")
        XCTAssertEqual(vm.phase, .idle)
        XCTAssertFalse(vm.isSearching)
    }

    /// A slow answer to an older search must not replace a newer one.
    func test_olderAnswer_neverReplacesANewerOne() async {
        // The first search fails and is waiting to be sent again when the text changes.
        search.answer = { [search] query, _, _ in
            if query == "lau" { throw CheapChartsService.Failure.searchFailed }
            return search.page([("1", "Laura", .film)])
        }
        await type("lau")
        await clock.advance(by: 0.6)
        await type("laura")
        await clock.advance(by: 0.7)
        XCTAssertEqual(rows, [["1"]])
        await clock.advance(by: 10)
        XCTAssertEqual(rows, [["1"]])
        XCTAssertEqual(search.searches.sorted(), ["lau", "lau movies+0", "lau seasons+0", "laura"])
    }

    // MARK: - Answers

    func test_rows_putTheBetterMatchFirst() async {
        search.answer = { [search] _, _, _ in
            search.page([("film", "Office Space", .film), ("s2", "The Office, Season 2", .series),
                         ("s1", "The Office, Season 1", .series)])
        }
        await type("the office")
        await clock.advance(by: 1)
        XCTAssertEqual(rows, [["s1", "s2"], ["film"]])
    }

    func test_rows_putFilmsFirstWhenBothMatch() async {
        search.answer = { [search] _, _, _ in
            search.page([("show", "Fargo, Season 1", .series), ("film", "Fargo", .film)])
        }
        await type("fargo")
        await clock.advance(by: 1)
        XCTAssertEqual(rows, [["film"], ["show"]])
    }

    func test_noMatches_saysWhatWasSearchedFor() async {
        await type("zzzzqq")
        await clock.advance(by: 1)
        XCTAssertEqual(vm.phase, .noMatches(query: "zzzzqq"))
    }

    /// The store dates the Star Wars trilogy 2030, and some titles not at all.
    func test_year_comesFromCheapChartsWhenTheStoreHasNone() async {
        vm = makeViewModel(TitleSearch(
            find: { _, _, _ in
                .init(candidates: ["1", "2", "3"].map {
                    .init(storeID: $0, title: "Star Wars", year: 2015, type: .film)
                }, more: [])
            },
            lookUp: { _ in
                [.sample(id: "1", year: 2030), .sample(id: "2", year: 0), .sample(id: "3", year: 1977)]
            }))
        await type("star wars")
        await clock.advance(by: 1)
        guard case .results(let results) = vm.phase else { return XCTFail("no results") }
        XCTAssertEqual(results.rows.first?.titles.map(\.year), [2015, 2015, 1977])
    }

    // MARK: - Failures

    /// The service is slow to find films and TV shows together with "the" among
    /// the words, and often fails.
    func test_searchWithThe_asksForFilmsAndShowsSeparately() async {
        search.answer = { [search] _, _, _ in
            search.page([("film", "The Lord of the Rings", .film), ("show", "The Rings of Power, Season 1", .series)],
                        more: [.film])
        }
        await type("lord of The rings")
        await clock.advance(by: 1)
        XCTAssertEqual(search.searches.sorted(), ["lord of The rings movies+0", "lord of The rings seasons+0"])
        XCTAssertEqual(rows, [["film"], ["show"]])
        XCTAssertEqual(search.lookUps, [["film", "show"]], "one request for both")
        guard case .results(let results) = vm.phase else { return XCTFail("no results") }
        XCTAssertEqual(results.rows.map(\.hasMore), [true, false])
    }

    /// A search the service could not run used to say that nothing was found.
    func test_failedSearch_isSentAgain() async {
        var failures = 2
        search.answer = { [search] _, kind, _ in
            if kind != .movies, failures > 0 {
                failures -= 1
                throw CheapChartsService.Failure.searchFailed
            }
            return search.page([("1", "Laura", .film), ("2", "Laura, Season 1", .series)])
        }
        await type("laura")
        await clock.advance(by: 0.6)
        XCTAssertEqual(search.searches.sorted(), ["laura", "laura movies+0", "laura seasons+0"])
        XCTAssertEqual(vm.phase, .searching)
        await clock.advance(by: 1)
        XCTAssertEqual(rows, [["1"], ["2"]])
    }

    /// A connection that was kept open and has died shows itself like this, and
    /// the next request opens a new one. It used to say "You’re offline".
    func test_lostConnection_isAskedAgain() async {
        search.answer = { [search] _, kind, _ in
            if kind == .all { throw URLError(.networkConnectionLost) }
            return search.page([("1", "Laura", .film)])
        }
        let services = search.services
        var failures = 1
        vm = makeViewModel(TitleSearch(find: services.find, lookUp: {
            if failures > 0 {
                failures -= 1
                throw URLError(.timedOut)
            }
            return try await services.lookUp($0)
        }))
        await type("laura")
        await clock.advance(by: 0.6)
        XCTAssertEqual(vm.phase, .searching)
        await clock.advance(by: 1)
        XCTAssertEqual(rows, [["1"]])
    }

    func test_failure_saysWhy() async {
        for (error, failure) in [(URLError(.notConnectedToInternet) as Error, SearchFailure.offline),
                                 (CheapChartsService.Failure.tooManyRequests, .busy),
                                 (iTunesLookupService.TooManyRequests(), .busy),
                                 (URLError(.badServerResponse), .unavailable)] {
            search.answer = { _, _, _ in throw error }
            await type("laura")
            vm.searchNow()
            await clock.advance(by: 1)
            XCTAssertEqual(vm.phase, .failed(failure, query: "laura"))
            await type("")
        }
    }

    func test_restoredConnection_searchesAgain() async {
        for (code, failure) in [(URLError.notConnectedToInternet, SearchFailure.offline),
                                (.timedOut, .unavailable)] {
            vm = makeViewModel(search.services)
            search.answer = { _, _, _ in throw URLError(code) }
            await type("laura")
            await clock.advance(by: 0.6)
            await clock.advance(by: 1)
            XCTAssertEqual(vm.phase, .failed(failure, query: "laura"))

            search.answer = { [search] _, _, _ in search.page([("1", "Laura", .film)]) }
            vm.connectionRestored()
            await settle()
            XCTAssertEqual(rows, [["1"]])
        }
    }

    /// However fast the text changes, neither service is asked more often than
    /// it allows.
    func test_neitherService_isAskedTooOften() async {
        var asked: [SearchPacer.Service: [Date]] = [:]
        search.answer = { [search, clock] query, _, _ in
            asked[.cheapCharts, default: []].append(clock.now)
            return search.page([(query, query, .film)])
        }
        let services = search.services
        vm = makeViewModel(TitleSearch(find: services.find, lookUp: { [clock] in
            asked[.apple, default: []].append(clock.now)
            return try await services.lookUp($0)
        }))

        for i in 0..<240 {
            // By turns "title 7" and "the title 8", which takes two requests.
            await type(i.isMultiple(of: 2) ? "title \(i)" : "the title \(i)")
            if i.isMultiple(of: 3) { vm.searchNow() }
            await clock.advance(by: 1.3)
        }
        for service in SearchPacer.Service.behindSearch {
            let times = asked[service] ?? []
            XCTAssertGreaterThan(times.count, service.limit, "the test reached the limit")
            for first in times {
                let inMinute = times.filter { $0 >= first && $0 < first.addingTimeInterval(SearchPacer.window) }
                XCTAssertLessThanOrEqual(inMinute.count, service.limit)
            }
        }
    }

    /// The results for the whole text follow soon after its last letter, at any
    /// speed, also for the third title in a row.
    func test_typingTitlesInARow_neverWaitsForTheLimit() async {
        // Nothing seen before, so that every search takes a request to each service.
        search.answer = { [search] query, _, _ in search.page([(query, query, .film)]) }
        for gap in [0.4, 1, 2, 3] {
            vm = makeViewModel(search.services)
            for title in ["the godfather", "good will hunting", "the lord of the rings"] {
                for end in title.indices {
                    await clock.advance(by: gap)
                    await type(String(title[...end]))
                }
                var waited = 0.0
                while vm.isSearching, waited < 30 {
                    await clock.advance(by: 0.5)
                    waited += 0.5
                }
                XCTAssertLessThanOrEqual(waited, 4, "\(title), at \(gap) s a letter")
                XCTAssertEqual(rows, [[title]])
            }
        }
    }

    /// The next letter mostly finds the same titles again.
    func test_titlesSeenBefore_areNotLookedUpAgain() async {
        search.answer = { [search] query, _, _ in
            search.page(query == "gild" ? [("1", "Gilda", .film), ("2", "The Gilded Age", .series)]
                                        : [("1", "Gilda", .film), ("3", "Gilda Live", .film)])
        }
        await type("gild")
        await clock.advance(by: 1)
        await type("gilda")
        await clock.advance(by: 1)
        XCTAssertEqual(rows, [["1", "3"]])
        XCTAssertEqual(search.lookUps, [["1", "2"], ["3"]])
    }

    // MARK: - Details

    func test_details_areLookedUpOnce() async {
        _ = search.page([("1", "Laura", .film)])
        let first = await vm.details(of: "1")
        let second = await vm.details(of: "1")
        XCTAssertEqual(first?.title, "Laura")
        XCTAssertEqual(second, first)
        let unknown = await vm.details(of: "2")
        XCTAssertNil(unknown)
        XCTAssertEqual(search.lookUps, [["1"], ["2"]])
    }

    // MARK: - Longer rows

    func test_loadMore_addsTheNextPageOfOneRow() async {
        search.answer = { [search] _, kind, offset in
            switch (kind, offset) {
            case (.all, 0):
                return search.page([("f1", "Batman", .film), ("s1", "Batman, Season 1", .series)],
                                   more: [.film, .series])
            case (.movies, 20):
                // One title again, which must not appear twice.
                return search.page([("f1", "Batman", .film), ("f2", "Batman Begins", .film)], more: [])
            default:
                XCTFail("unexpected \(kind) at \(offset)")
                return search.page([])
            }
        }
        await type("batman")
        await clock.advance(by: 1)
        vm.loadMore(.film)
        vm.loadMore(.film)
        await settle()
        XCTAssertEqual(rows, [["f1", "f2"], ["s1"]])

        vm.loadMore(.film)
        await settle()
        XCTAssertEqual(search.searches, ["batman", "batman movies+20"], "the row has ended")
    }

    /// A page can hold nothing new and still have more behind it.
    func test_loadMore_passesOverAPageWithNothingNew() async {
        search.answer = { [search] _, _, offset in
            offset < 40 ? search.page([("f1", "Batman", .film)], more: [.film])
                        : search.page([("f2", "Batman Begins", .film)])
        }
        await type("batman")
        await clock.advance(by: 1)
        vm.loadMore(.film)
        await settle()
        XCTAssertEqual(rows, [["f1", "f2"]])
    }

    func test_loadMore_canBeTriedAgain() async {
        search.answer = { [search] _, _, offset in
            if offset > 0 { throw URLError(.networkConnectionLost) }
            return search.page([("f1", "Batman", .film)], more: [.film])
        }
        await type("batman")
        await clock.advance(by: 1)
        vm.loadMore(.film)
        await clock.advance(by: 1)
        guard case .results(let failed) = vm.phase else { return XCTFail("no results") }
        XCTAssertEqual(failed.rows[0].paging, .failed)
        XCTAssertEqual(rows, [["f1"]])

        search.answer = { [search] _, _, _ in search.page([("f2", "Batman Begins", .film)]) }
        vm.loadMore(.film)
        await settle()
        XCTAssertEqual(rows, [["f1", "f2"]])
    }
}
