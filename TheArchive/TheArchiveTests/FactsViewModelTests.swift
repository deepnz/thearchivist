import XCTest
@testable import TheArchive

@MainActor
final class FactsViewModelTests: XCTestCase {

    private let clock = TestClock()
    private var asked: [String] = []
    private var store: [String: iTunesResult] = [:]
    private var fails: (String) -> Error? = { _ in nil }
    private var archived: FactsArchive.Contents? = nil

    private func note(_ request: String) throws {
        asked.append(request)
        if let error = fails(request) { throw error }
    }

    private func makeViewModel() -> FactsViewModel {
        let sources = FactSources(
            store: { ids in
                try self.note("store \(ids.joined(separator: ","))")
                return ids.compactMap { self.store[$0] }
            },
            seasons: { show in
                try self.note("seasons \(show)")
                return [1, 2, 3].map { .sample(id: "s\($0)", title: "Columbo, Season \($0)", type: .series) }
            },
            details: { ids, type in
                try self.note("details \(ids.joined(separator: ","))")
                return type == .film ? ids.map { .init(storeID: $0, has4K: true, imdbID: "tt\($0)") } : []
            },
            history: { ids, _ in
                try self.note("history \(ids.joined(separator: ","))")
                return ids.map { .init(storeID: $0, points: [.init(date: "2020-01-01", price: 20)],
                                       lowest: .init(date: "2021-01-01", price: 5)) }
            },
            lows: { _ in ["7", "8"] },
            people: { ids in
                try self.note("people \(ids.sorted().joined(separator: ","))")
                return ids.map { .init(imdbID: $0, series: [NamedLink(id: "Q1", name: "Noir")]) }
            },
            set: { kind, name, now in
                try self.note("set \(kind.id)")
                return CollectionSet(kind: kind, name: name, members: [
                    .init(title: "Laura", year: 1944, storeIDs: ["1"], imdbID: "tt1"),
                    .init(title: "Gilda", year: 1946, storeIDs: ["2"], imdbID: "tt2"),
                    .init(title: "Lost", year: 1920, storeIDs: [], imdbID: "tt3"),
                ], checked: now)
            })
        return FactsViewModel(sources: sources, archive: FactsArchive(load: { self.archived }, save: { self.archived = $0 }),
                              pacer: RequestPacer(now: { self.clock.now }, sleep: { try await self.clock.sleep($0) }),
                              storefront: { "us" })
    }

    private func item(_ id: String, _ title: String = "Laura", type: MediaType = .film,
                      isWanted: Bool = false) -> TheArchive.LibraryItem {
        TheArchive.LibraryItem(id: "item-\(id)", catalogID: "MV-0001", iTunesID: id, title: title, year: 1944, type: type,
                               artworkURL: "", genres: [], watched: false, dateAdded: clock.now,
                               holding: Holding(isWanted: isWanted))
    }

    private func sell(_ id: String, _ price: Double, type: MediaType = .film, show: String? = nil) {
        var title = iTunesResult.sample(id: id, type: type)
        (title.price, title.showID) = (price, show)
        store[id] = title
    }

    /// Lets it work through everything it has to do.
    private func finish() async {
        for _ in 0..<12 { await clock.advance(by: 20) }
    }

    func test_refresh_marksTitlesThatLeftTheStore() async {
        sell("1", 9.99)
        let vm = makeViewModel()
        let library = [item("1"), item("2", "Gilda"), item("3", "Vertigo", isWanted: true)]
        vm.refresh(library)
        await finish()
        XCTAssertEqual(vm.shelves(for: library).gone.map(\.title), ["Gilda"], "a wanted title is no loss")

        sell("2", 5)
        vm.take([store["2"]!])
        XCTAssertEqual(vm.shelves(for: library).gone, [], "it can come back")
    }

    func test_refresh_doesNotTakeAnEmptyAnswerForAnEmptyStore() async {
        let vm = makeViewModel()
        let library = [item("1"), item("2")]
        vm.refresh(library)
        await finish()
        XCTAssertEqual(vm.shelves(for: library).gone, [])
    }

    func test_refresh_worksThroughTheLibraryOnce() async {
        sell("1", 9.99); sell("2", 5); sell("3", 20, type: .series, show: "27")
        let vm = makeViewModel()
        let library = [item("1"), item("2", isWanted: true), item("3", "Columbo, Season 1", type: .series)]
        vm.refresh(library)
        await finish()

        XCTAssertEqual(asked.prefix(2), ["store 2,1,3", "history 2"], "wanted titles come first, and only they need past prices")
        XCTAssertEqual(vm.facts["1"]?.price, 9.99)
        XCTAssertEqual(vm.facts["1"]?.has4K, true)
        XCTAssertEqual(vm.facts["2"]?.isAtLowest, true)
        XCTAssertFalse(vm.isRefreshing)
        for request in ["people tt1,tt2", "set series:Q1", "seasons 27", "set best-picture"] {
            XCTAssertTrue(asked.contains(request), request)
        }

        let count = asked.count
        vm.refresh(library)
        await finish()
        XCTAssertEqual(asked.count, count, "nothing has had time to change")

        await clock.advance(by: 7 * 3_600)
        vm.refresh(library)
        await finish()
        XCTAssertEqual(asked.dropFirst(count), ["store 2"], "the wanted title's price is looked at again")
    }

    func test_facts_areKeptForTheNextLaunch() async {
        sell("1", 9.99)
        var vm = makeViewModel()
        vm.refresh([item("1")])
        await finish()
        asked = []
        vm = makeViewModel()
        vm.refresh([item("1")])
        await finish()
        XCTAssertEqual(asked, [])
        XCTAssertEqual(vm.facts["1"]?.price, 9.99)
    }

    func test_factsOfAnotherCountrysStore_areNotUsed() async {
        archived = .init(storefront: "de", facts: ["1": TitleFacts(price: 1, checked: [.store: clock.now])])
        sell("1", 9.99)
        let vm = makeViewModel()
        vm.refresh([item("1")])
        await finish()
        XCTAssertEqual(vm.facts["1"]?.price, 9.99)
    }

    func test_aFailingTitle_doesNotHoldUpTheRest() async {
        sell("1", 9.99)
        fails = { $0.hasPrefix("details") ? CheapChartsService.Failure.searchFailed : nil }
        let vm = makeViewModel()
        vm.refresh([item("1")])
        await finish()
        XCTAssertEqual(asked.filter { $0.hasPrefix("details") }.count, 1)
        XCTAssertTrue(asked.contains("set best-picture"))
    }

    func test_offline_stopsAtOnce() async {
        fails = { _ in URLError(.notConnectedToInternet) }
        let vm = makeViewModel()
        vm.refresh([item("1")])
        await finish()
        XCTAssertEqual(asked.count, 1)
        XCTAssertFalse(vm.isRefreshing)
    }

    func test_aTitleThatLeftTheStore_hasNoPrice() async {
        sell("1", 9.99)
        let vm = makeViewModel()
        vm.refresh([item("1")])
        await finish()
        store = [:]
        await clock.advance(by: 4 * 86_400)
        vm.refresh([item("1")])
        await finish()
        XCTAssertNotNil(vm.facts["1"])
        XCTAssertNil(vm.facts["1"]?.price)
    }

    func test_detailsOfASearchResult_areNotKept() async {
        let vm = makeViewModel()
        var title = iTunesResult.sample(id: "5")
        title.price = 3
        let task = Task { await vm.details(of: title) }
        await finish()
        let facts = await task.value
        XCTAssertEqual(facts.price, 3)
        XCTAssertTrue(facts.has4K)
        XCTAssertEqual(facts.series.map(\.name), ["Noir"])
        XCTAssertNil(vm.facts["5"])
    }

    // MARK: - Sets

    func test_startedSets_leaveOutWhatCannotBeHad() async throws {
        sell("1", 9.99)
        let vm = makeViewModel()
        let library = [item("1")]
        vm.refresh(library)
        await finish()
        let started = vm.startedSets(in: library)
        XCTAssertEqual(started.count, 1, "the same film is missing from both sets")
        XCTAssertEqual(started.first?.owned, 1)
        XCTAssertEqual(started.first?.total, 2)
        XCTAssertEqual(started.first?.missing.map(\.title), ["Gilda"])
        XCTAssertTrue(vm.startedSets(in: [item("1"), item("2")]).isEmpty, "complete")
        XCTAssertEqual(vm.startedSets(in: [item("1"), item("2", isWanted: true)]).first?.owned, 1, "wanted is not owned")
    }

    func test_show_keepsOneOfEachSeason() async throws {
        let titles = ["Lost, Season 2", "Lost, Season 1", "Lost: Deluxe Edition, Season 1", "Lost, The Complete Series",
                      "Lost, Season 3, Pt. 1", "Lost, Season 3", "Lost, Staffel 2"]
        let seasons = titles.enumerated().map { iTunesResult.sample(id: "\($0)", title: $1, type: .series) }
        let set = try XCTUnwrap(CollectionSet.show(id: "9", seasons: seasons, now: clock.now))
        XCTAssertEqual(set.name, "Lost")
        XCTAssertEqual(set.members.map(\.title), ["Lost, Season 1", "Lost, Season 2", "Lost, Season 3"])

        let facts = Dictionary(uniqueKeysWithValues: ["a", "b"].map { ($0, TitleFacts(showID: "9")) })
        func owned(_ title: String) -> Int {
            SetProgress(set, library: [item("a", title, type: .series)], facts: facts).owned
        }
        XCTAssertEqual(owned("Lost, Staffel 2"), 1, "another edition of a season is that season")
        XCTAssertEqual(owned("Lost, Season 3, Pt. 2"), 1)
        XCTAssertEqual(owned("Lost, The Complete Series"), 3)
    }

    func test_quote_findsABundleThatCostsLess() async {
        func film(_ id: String, _ price: Double?, _ bundle: FilmBundle?) -> iTunesResult {
            var film = iTunesResult.sample(id: id)
            (film.price, film.bundle) = (price, bundle)
            return film
        }
        let cheap = FilmBundle(id: "b", name: "Trilogy", price: 15), dear = FilmBundle(id: "c", name: "All", price: 90)
        let quote = CollectionSet.quote(for: [film("1", 10, cheap), film("2", 10, cheap), film("3", 10, dear), film("4", nil, cheap)])
        XCTAssertEqual(quote?.singly, 30)
        XCTAssertEqual(quote?.count, 3)
        XCTAssertEqual(quote?.bundle, cheap)
        XCTAssertEqual(quote?.saving, 5)
        XCTAssertNil(CollectionSet.quote(for: [film("4", nil, nil)]))
    }
}
