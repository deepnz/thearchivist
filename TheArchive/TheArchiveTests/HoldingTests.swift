import CloudKit
import XCTest
@testable import TheArchive

final class HoldingTests: XCTestCase {

    private func item(_ title: String = "Laura", id: String = "1", year: Int = 1944, type: MediaType = .film,
                      watched: Bool = false, holding: Holding = Holding()) -> TheArchive.LibraryItem {
        TheArchive.LibraryItem(id: "item-\(id)", catalogID: "MV-0001", iTunesID: id, title: title, year: year,
                               type: type, artworkURL: "", genres: [], watched: watched,
                               dateAdded: Date(timeIntervalSince1970: 1_700_000_000), holding: holding)
    }

    // MARK: - Saving

    func test_aTitleSavedBeforeThereWasOne_isOwned() {
        let record = item().toCKRecord()
        XCTAssertNil(record["holding"], "nothing to keep needs no field")
        XCTAssertEqual(TheArchive.LibraryItem(record: record)?.holding.isWanted, false)
    }

    func test_holding_survivesSaving() {
        let holding = Holding(isWanted: true, targetPrice: 4.99, pricePaid: 12.5, stars: 4, discs: [.uhd, .dvd],
                              lastWatched: Date(timeIntervalSince1970: 1_750_000_000), notes: "Steelbook “first” edition\nShelf 2")
        XCTAssertEqual(TheArchive.LibraryItem(record: item(holding: holding).toCKRecord())?.holding, holding)
    }

    func test_holding_backToNothing_clearsTheField() {
        var saved = item(holding: Holding(stars: 3))
        saved.ckRecord = saved.toCKRecord()
        saved.holding.stars = nil
        XCTAssertNil(saved.toCKRecord()["holding"])
    }

    func test_holding_readsWhatItCan() {
        let holding = Holding(stored: #"{"isWanted":true,"stars":"many","discs":["uhd","laserdisc"],"later":1}"#)
        XCTAssertEqual(holding, Holding(isWanted: true, discs: [.uhd]))
        XCTAssertEqual(Holding(stored: "not JSON"), Holding())
    }

    func test_rebased_keepsWhatEachSideChanged() {
        let base = item(holding: Holding(isWanted: true, targetPrice: 5))
        var here = base, there = base
        here.holding.stars = 5
        there.holding.isWanted = false
        there.holding.targetPrice = nil
        XCTAssertEqual(here.rebased(onto: there, since: base).holding, Holding(stars: 5))
    }

    // MARK: - Sections and filters

    func test_sections_keepWantedTitlesApart() {
        let items = [item("Laura", id: "1"), item("Gilda", id: "2", holding: Holding(isWanted: true)),
                     item("Columbo, Season 1", id: "3", type: .series)]
        func titles(_ type: TypeFilter) -> [String] { LibraryViewModel.section(items, type).map(\.title) }
        XCTAssertEqual(titles(.all), ["Laura", "Columbo, Season 1"])
        XCTAssertEqual(titles(.film), ["Laura"])
        XCTAssertEqual(titles(.wanted), ["Gilda"])
    }

    @MainActor
    func test_page_ofAList_showsWantedTitlesToo() async {
        let vm = LibraryViewModel(store: FakeStore())
        vm.items = [item("Laura", id: "1"), item("Gilda", id: "2", holding: Holding(isWanted: true))]
        XCTAssertEqual(vm.page(for: Watchlist(id: "l", name: "Noir", itemIDs: ["1", "2"]), genre: nil).titles.count, 2)
        XCTAssertEqual(vm.page(for: nil, genre: nil).titles.map(\.title), ["Laura"])
        XCTAssertEqual(vm.sortedTitles.count, 2, "any title can go on a list")
    }

    func test_filter_byEachKind() {
        let old = item(year: 1944, watched: true, holding: Holding(discs: [.bluRay]))
        let new = item(year: 2024)
        let facts = TitleFacts(minutes: 88, has4K: true, hdr: "Dolby Vision", checked: [.details: Date()])

        XCTAssertTrue(LibraryFilter(watched: .watched).matches(old, nil))
        XCTAssertFalse(LibraryFilter(watched: .unwatched).matches(old, nil))
        XCTAssertTrue(LibraryFilter(format: .disc).matches(old, nil))
        XCTAssertTrue(LibraryFilter(format: .dolbyVision).matches(new, facts))
        XCTAssertFalse(LibraryFilter(format: .atmos).matches(new, facts))
        XCTAssertFalse(LibraryFilter(format: .noFourK).matches(new, nil), "not known yet")
        XCTAssertTrue(LibraryFilter(length: .short).matches(new, facts))
        XCTAssertFalse(LibraryFilter(length: .short).matches(new, nil))
        XCTAssertTrue(LibraryFilter(decade: 1940).matches(old, nil))
        XCTAssertFalse(LibraryFilter(watched: .watched, decade: 2020).matches(new, facts))
    }

    func test_sort_putsTitlesWithoutAValueLast() {
        let items = [item("A", id: "1"), item("B", id: "2", holding: Holding(stars: 2)),
                     item("C", id: "3", holding: Holding(stars: 5)), item("D", id: "4")]
        XCTAssertEqual(LibraryViewModel.sort(items, by: .stars).map(\.title), ["C", "B", "A", "D"])
        let facts = ["1": TitleFacts(price: 9.99), "4": TitleFacts(price: 4.99)]
        XCTAssertEqual(LibraryViewModel.sort(items, by: .cheapest, facts: facts).map(\.title), ["D", "A", "B", "C"])
    }

    // MARK: - Prices

    func test_isWorthBuying_goesByTheTargetOrTheLowest() {
        var facts = TitleFacts(price: 7.99, lowest: PricePoint(date: "2024-01-01", price: 7.99), highest: 14.99)
        XCTAssertTrue(item(holding: Holding(isWanted: true)).isWorthBuying(facts))
        XCTAssertFalse(item(holding: Holding(isWanted: true, targetPrice: 4.99)).isWorthBuying(facts))
        XCTAssertTrue(item(holding: Holding(isWanted: true, targetPrice: 7.99)).isWorthBuying(facts))
        XCTAssertFalse(item().isWorthBuying(facts), "owned already")
        facts.highest = 7.99
        XCTAssertFalse(facts.isAtLowest, "it has never cost anything else")
    }

    func test_gained4K_countsOnlyAfterItWasAdded() {
        let facts = { TitleFacts(has4K: true, turned4K: $0) }
        XCTAssertTrue(item().hasGained4K(facts("2025-02-01")))
        XCTAssertFalse(item().hasGained4K(facts("2020-02-01")))
        XCTAssertFalse(item(holding: Holding(isWanted: true)).hasGained4K(facts("2025-02-01")))
    }

    // MARK: - A title's page

    @MainActor
    func test_wanted_thenOwned() async {
        let library = LibraryViewModel(store: FakeStore())
        library.load([])
        let actions = TitleActions(title: .sample(), library: library, watchlists: WatchlistViewModel(store: FakeStore()))
        XCTAssertEqual(actions.toggleWanted(), "Wanted. Its price is on your Wanted shelf.")
        XCTAssertTrue(actions.isWanted)
        actions.update { $0.targetPrice = 4.99 }
        XCTAssertEqual(actions.addToLibrary(), "It’s yours. Moved from Wanted to your library.")
        XCTAssertEqual(actions.item?.holding, Holding(), "a target means nothing any more")
        XCTAssertEqual(library.items.count, 1)

        _ = actions.toggleWatched()
        XCTAssertNotNil(actions.item?.holding.lastWatched)
        actions.rate(4)
        actions.toggle(.dvd)
        actions.toggle(.uhd)
        XCTAssertEqual(actions.item?.holding.discs, [.uhd, .dvd])
        actions.rate(4)
        XCTAssertNil(actions.item?.holding.stars, "the same star again takes them off")

        _ = actions.removeFromLibrary()
        _ = actions.toggleWanted()
        XCTAssertEqual(actions.toggleWanted(), "Taken off Wanted.")
        XCTAssertTrue(library.items.isEmpty)
    }
}
