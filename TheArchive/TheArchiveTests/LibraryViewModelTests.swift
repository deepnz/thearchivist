import XCTest
@testable import TheArchive

final class LibraryViewModelTests: XCTestCase {

    func makeItem(title: String, year: Int, type: MediaType, genres: [String] = [], watched: Bool = false) -> TheArchive.LibraryItem {
        TheArchive.LibraryItem(id: UUID().uuidString, catalogID: "MV-0001", iTunesID: UUID().uuidString,
                    title: title, year: year, type: type, artworkURL: "",
                    genres: genres, watched: watched, dateAdded: Date())
    }

    func test_filterByType_films() {
        let items = [
            makeItem(title: "Inception", year: 2010, type: MediaType.film),
            makeItem(title: "Breaking Bad", year: 2008, type: MediaType.series),
        ]
        let result = LibraryViewModel.filter(items, type: .film, genre: nil, query: "")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].title, "Inception")
    }

    func test_filterByGenre() {
        let items = [
            makeItem(title: "Inception", year: 2010, type: MediaType.film, genres: ["Sci-Fi"]),
            makeItem(title: "Goodfellas", year: 1990, type: MediaType.film, genres: ["Crime"]),
        ]
        let result = LibraryViewModel.filter(items, type: .all, genre: "Sci-Fi", query: "")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].title, "Inception")
    }

    func test_filterByQuery_caseInsensitive() {
        let items = [
            makeItem(title: "Inception", year: 2010, type: MediaType.film),
            makeItem(title: "Interstellar", year: 2014, type: MediaType.film),
        ]
        let result = LibraryViewModel.filter(items, type: .all, genre: nil, query: "inter")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].title, "Interstellar")
    }

    func test_sortAZ() {
        let items = [
            makeItem(title: "Zoolander", year: 2001, type: MediaType.film),
            makeItem(title: "Alien", year: 1979, type: MediaType.film),
        ]
        let sorted = LibraryViewModel.sort(items, by: .az)
        XCTAssertEqual(sorted[0].title, "Alien")
    }

    func test_sortZA() {
        let items = [
            makeItem(title: "Alien", year: 1979, type: MediaType.film),
            makeItem(title: "Zoolander", year: 2001, type: MediaType.film),
        ]
        XCTAssertEqual(LibraryViewModel.sort(items, by: .za).map(\.title), ["Zoolander", "Alien"])
    }

    /// Season 10 used to sort between seasons 1 and 2.
    func test_sort_putsSeasonsInOrder() {
        let items = ["Lost, Season 10", "Lost, Season 2", "Lost, Season 1"].map {
            makeItem(title: $0, year: 2004, type: MediaType.series)
        }
        let inOrder = ["Lost, Season 1", "Lost, Season 2", "Lost, Season 10"]
        XCTAssertEqual(LibraryViewModel.sort(items, by: .az).map(\.title), inOrder)
        XCTAssertEqual(LibraryViewModel.sort(items, by: .za).map(\.title), inOrder.reversed())
        XCTAssertEqual(LibraryViewModel.sort(items, by: .yearNewest).map(\.title), inOrder)
    }

    /// By the store's whole title, "Planet Earth, Series 1" came after
    /// "Planet Earth III", and its card reads only "Planet Earth".
    func test_sort_goesByTheNameOnTheCard() {
        let items = ["Planet Earth III", "Planet Earth, Series 1", "Planet Earth Diaries"].map {
            makeItem(title: $0, year: 2006, type: MediaType.series)
        }
        XCTAssertEqual(LibraryViewModel.sort(items, by: .az).map(\.title),
                       ["Planet Earth, Series 1", "Planet Earth Diaries", "Planet Earth III"])
    }

    /// iCloud returns titles in no order, so two of one name need one here.
    func test_sort_putsFilmsOfOneNameInOrder() {
        let items = [2021, 1984].map { makeItem(title: "Dune", year: $0, type: MediaType.film) }
        XCTAssertEqual(LibraryViewModel.sort(items, by: .az).map(\.year), [1984, 2021])
    }

    func test_sortByYear() {
        let items = [
            makeItem(title: "Heat", year: 1995, type: MediaType.film),
            makeItem(title: "Alien", year: 1979, type: MediaType.film),
            makeItem(title: "Arrival", year: 2016, type: MediaType.film),
        ]
        XCTAssertEqual(LibraryViewModel.sort(items, by: .yearNewest).map(\.year), [2016, 1995, 1979])
        XCTAssertEqual(LibraryViewModel.sort(items, by: .yearOldest).map(\.year), [1979, 1995, 2016])
    }

    func test_sortNewestAdded() {
        var older = makeItem(title: "Older", year: 2000, type: MediaType.film)
        older.dateAdded = Date(timeIntervalSince1970: 0)
        var newer = makeItem(title: "Newer", year: 2000, type: MediaType.film)
        newer.dateAdded = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(LibraryViewModel.sort([older, newer], by: .newestAdded).map(\.title),
                       ["Newer", "Older"])
    }

    func test_filter_combinesTypeGenreAndQuery() {
        let items = [
            makeItem(title: "Alien", year: 1979, type: MediaType.film, genres: ["Sci-Fi"]),
            makeItem(title: "Aliens", year: 1986, type: MediaType.film, genres: ["Action"]),
            makeItem(title: "Alien Worlds", year: 2020, type: MediaType.series, genres: ["Sci-Fi"]),
        ]
        let result = LibraryViewModel.filter(items, type: .film, genre: "Sci-Fi", query: "alien")
        XCTAssertEqual(result.map(\.title), ["Alien"])
    }

    func test_genrePills_fromFilteredItems() {
        let items = [
            makeItem(title: "Inception", year: 2010, type: MediaType.film, genres: ["Sci-Fi", "Thriller"]),
            makeItem(title: "Goodfellas", year: 1990, type: MediaType.film, genres: ["Crime"]),
        ]
        let pills = LibraryViewModel.genrePills(from: items)
        XCTAssertTrue(pills.contains("Sci-Fi"))
        XCTAssertTrue(pills.contains("Thriller"))
        XCTAssertTrue(pills.contains("Crime"))
        XCTAssertEqual(pills, pills.sorted()) // alphabetical
    }

    /// SwiftUI redraws a poster only when its title compares unequal.
    @MainActor
    func test_item_differsOnceWatched() {
        let item = makeItem(title: "Inception", year: 2010, type: MediaType.film)
        var watched = item
        watched.watched = true
        XCTAssertNotEqual(item, watched)
    }

    /// A watchlist can hold an ID whose title has since left the library.
    func test_scope_returnsOnlyTheListsTitles() {
        let laura = makeItem(title: "Laura", year: 1944, type: MediaType.film)
        let gilda = makeItem(title: "Gilda", year: 1946, type: MediaType.film)
        let list = Watchlist(id: "w1", name: "Noir", itemIDs: [gilda.iTunesID, "gone"])
        XCTAssertEqual(LibraryViewModel.scope([laura, gilda], to: list).map(\.title), ["Gilda"])
    }

    /// The type picks a section of the library. A watchlist shows its films
    /// and series together, whichever section was showing before it.
    @MainActor
    func test_page_typeNarrowsTheLibraryButNotAList() {
        let vm = LibraryViewModel(store: FakeStore())
        let laura = makeItem(title: "Laura", year: 1944, type: MediaType.film, genres: ["Mystery"])
        let gilda = makeItem(title: "Gilda", year: 1946, type: MediaType.film, genres: ["Drama"])
        let peaks = makeItem(title: "Twin Peaks", year: 1990, type: MediaType.series, genres: ["Crime"])
        vm.items = [laura, gilda, peaks]
        vm.typeFilter = .series
        let list = Watchlist(id: "w1", name: "Weekend", itemIDs: [peaks.iTunesID, gilda.iTunesID])

        XCTAssertEqual(vm.page(for: nil, genre: nil).titles.map(\.title), ["Twin Peaks"])
        XCTAssertEqual(vm.page(for: list, genre: nil).titles.map(\.title), ["Gilda", "Twin Peaks"])
        XCTAssertEqual(vm.page(for: list, genre: nil).genres, ["Crime", "Drama"])
        XCTAssertEqual(vm.sortedTitles.map(\.title), ["Gilda", "Laura", "Twin Peaks"])
    }

    /// A chosen genre can be missing from the next section. Applying it there
    /// would empty the grid with no pill to clear it.
    @MainActor
    func test_page_ignoresGenreTheSectionLacks() {
        let vm = LibraryViewModel(store: FakeStore())
        vm.items = [
            makeItem(title: "Laura", year: 1944, type: MediaType.film, genres: ["Mystery"]),
            makeItem(title: "Twin Peaks", year: 1990, type: MediaType.series, genres: ["Crime"]),
        ]

        XCTAssertEqual(vm.page(for: nil, genre: "Mystery").titles.map(\.title), ["Laura"])
        XCTAssertEqual(vm.page(for: nil, genre: "Mystery").genre, "Mystery")

        vm.typeFilter = .series
        XCTAssertEqual(vm.page(for: nil, genre: "Mystery").titles.map(\.title), ["Twin Peaks"])
        XCTAssertNil(vm.page(for: nil, genre: "Mystery").genre)
    }

    /// A page is kept until something about it changes.
    @MainActor
    func test_page_followsEveryChange() {
        let vm = LibraryViewModel(store: FakeStore())
        let laura = makeItem(title: "Laura", year: 1944, type: MediaType.film)
        let gilda = makeItem(title: "Gilda", year: 1946, type: MediaType.film)
        vm.items = [laura, gilda]
        XCTAssertEqual(vm.page(for: nil, genre: nil).titles.map(\.title), ["Gilda", "Laura"])

        vm.sortOrder = .za
        XCTAssertEqual(vm.page(for: nil, genre: nil).titles.map(\.title), ["Laura", "Gilda"])

        vm.items[0].watched = true
        XCTAssertEqual(vm.page(for: nil, genre: nil).titles.map(\.watched), [true, false])

        var list = Watchlist(id: "w1", name: "Noir", itemIDs: [])
        XCTAssertEqual(vm.page(for: list, genre: nil).titles, [])
        list.itemIDs = [gilda.iTunesID]
        XCTAssertEqual(vm.page(for: list, genre: nil).titles.map(\.title), ["Gilda"])
    }
}

// MARK: - Adding, changing and removing

@MainActor
extension LibraryViewModelTests {

    /// An empty library that has loaded.
    private func makeLoaded(_ store: FakeStore) -> LibraryViewModel {
        let vm = LibraryViewModel(store: store)
        vm.load([])
        return vm
    }

    /// Pressing Add twice in the seconds before the title appeared used to add
    /// it twice.
    func test_add_twice_addsOnce() async {
        let store = FakeStore()
        store.isHolding = true
        let vm = makeLoaded(store)
        vm.add(.sample())
        await settle()
        vm.add(.sample())
        await store.release()
        XCTAssertEqual(vm.items.count, 1)
        XCTAssertEqual(store.savedItems.count, 1)
    }

    /// It shows at once and gets its number when the store has one.
    func test_add_showsBeforeItIsNumbered() async {
        let vm = makeLoaded(FakeStore())
        let added = vm.add(.sample(genre: "Drama"))
        XCTAssertNil(added.catalogNumber)
        XCTAssertEqual(added.catalogLabel, "MV-····")
        XCTAssertEqual(vm.items.map(\.title), ["Laura"])
        XCTAssertEqual(vm.items[0].genres, ["Drama"])
        await settle()
        XCTAssertEqual(vm.items[0].catalogID, "MV-0001")
    }

    /// "Action & Adventure" used to be a third genre beside Action and Adventure.
    func test_storeGenres_becomeTheAppsOwnTags() {
        let vm = makeLoaded(FakeStore())
        vm.add(.sample(genre: "Sci-Fi & Fantasy"))
        XCTAssertEqual(vm.items[0].genres, ["Sci-Fi", "Fantasy"])
        XCTAssertEqual(Genre.tags(from: ["Nonfiction", "Documentary"]), ["Documentary"])
    }

    /// Films and TV shows are numbered apart, each above the highest in use.
    func test_add_numbersAboveTheLibrary() async {
        let vm = makeLoaded(FakeStore())
        var old = makeItem(title: "Gilda", year: 1946, type: .film)
        old.catalogID = "MV-0041"
        vm.items = [old]
        vm.add(.sample())
        vm.add(.sample(id: "2", title: "Columbo, Season 1", type: .series))
        await settle()
        XCTAssertEqual(vm.items.map(\.catalogID), ["MV-0041", "MV-0042", "SV-0001"])
    }

    /// Edits made while a save is on its way used to be undone by its reply.
    func test_editsDuringASave_areKeptAndSaved() async {
        let store = FakeStore()
        let vm = makeLoaded(store)
        let id = vm.add(.sample()).id
        await settle()
        store.isHolding = true
        vm.update(id) { $0.watched = true }
        await settle()
        vm.update(id) { $0.genres = ["Mystery"] }
        vm.update(id) { $0.genres = ["Mystery", "Drama"] }
        await store.release()

        XCTAssertEqual(vm.items[0].genres, ["Mystery", "Drama"])
        XCTAssertTrue(vm.items[0].watched)
        XCTAssertEqual(store.savedItems.map(\.genres), [[], [], ["Mystery", "Drama"]])
        XCTAssertNotNil(vm.items[0].ckRecord)
    }

    /// The first save brings back what another Apple TV did to the title. The
    /// next one, for an edit made in the meantime, must not undo that.
    func test_editsDuringASave_keepWhatAnotherAppleTVChanged() async {
        let store = FakeStore()
        let vm = makeLoaded(store)
        let id = vm.add(.sample(genre: "Drama")).id
        await settle()
        store.changeItemElsewhere = { $0.genres = ["Drama", "Mystery"] }
        store.isHolding = true
        vm.update(id) { $0.watched = true }
        await settle()
        vm.update(id) { $0.watched = false }
        await store.release()
        XCTAssertEqual(store.savedItems.map(\.genres), [["Drama"], ["Drama"], ["Drama", "Mystery"]])
        XCTAssertEqual(store.savedItems.map(\.watched), [false, true, false])
        XCTAssertEqual(vm.items[0].genres, ["Drama", "Mystery"])
        XCTAssertFalse(vm.items[0].watched)
    }

    func test_update_withoutAChange_savesNothing() async {
        let store = FakeStore()
        let vm = makeLoaded(store)
        let id = vm.add(.sample()).id
        await settle()
        vm.update(id) { $0.watched = false }
        await settle()
        XCTAssertEqual(store.savedItems.count, 1)
    }

    /// Added offline: kept, reported, and saved with a number once back online.
    func test_addOffline_isSavedOnceBackOnline() async {
        let store = FakeStore()
        store.isOffline = true
        let vm = makeLoaded(store)
        let id = vm.add(.sample()).id
        await settle()
        XCTAssertEqual(vm.unsavedIDs, [id])
        XCTAssertNil(vm.items[0].catalogNumber)

        store.isOffline = false
        vm.retryUnsaved()
        await settle()
        XCTAssertTrue(vm.unsavedIDs.isEmpty)
        XCTAssertEqual(store.savedItems.map(\.catalogID), ["MV-0001"])
    }

    /// Removed while its first save is still going: the delete has to follow
    /// the save, or the title would be back at the next launch.
    func test_removeDuringASave_deletesAfterIt() async {
        let store = FakeStore()
        store.isHolding = true
        let vm = makeLoaded(store)
        let item = vm.add(.sample())
        await settle()
        vm.remove(item)
        XCTAssertTrue(vm.items.isEmpty)
        XCTAssertEqual(store.deletedItemIDs, [])
        await store.release()
        XCTAssertEqual(store.savedItems.count, 1)
        XCTAssertEqual(store.deletedItemIDs, ["1"])
        XCTAssertTrue(vm.items.isEmpty)
    }

    /// Never saved, so there is nothing to delete, online or not.
    func test_remove_ofATitleNeverSaved_staysRemoved() async {
        let store = FakeStore()
        store.isOffline = true
        let vm = makeLoaded(store)
        let item = vm.add(.sample())
        await settle()
        vm.remove(item)
        await settle()
        XCTAssertTrue(vm.items.isEmpty)
        XCTAssertTrue(vm.unsavedIDs.isEmpty)
        XCTAssertNil(vm.removalFailure)
    }

    // MARK: - Loading

    /// Titles saved as "MV-????" get a number the next time the library loads.
    func test_load_numbersTitlesThatHaveNone() async {
        let vm = LibraryViewModel(store: FakeStore())
        var numbered = makeItem(title: "Gilda", year: 1946, type: .film)
        numbered.catalogID = "MV-0007"
        var waiting = makeItem(title: "Laura", year: 1944, type: .film)
        waiting.catalogID = "MV-????"
        vm.load([numbered, waiting])
        await settle()
        XCTAssertEqual(vm.items.map(\.catalogID), ["MV-0007", "MV-0008"])
    }

    /// A title added before the library has loaded can turn out to be in it.
    /// Saved straight away, it would then be in iCloud twice.
    func test_addBeforeTheLibraryHasLoaded_makesNoSecondCopy() async {
        let store = FakeStore()
        let vm = LibraryViewModel(store: store)
        vm.add(.sample(id: "1", title: "Laura"))
        vm.add(.sample(id: "2", title: "Gilda"))
        await settle()
        XCTAssertTrue(store.savedItems.isEmpty)
        XCTAssertEqual(vm.unsavedIDs.count, 2)

        var gilda = makeItem(title: "Gilda", year: 1946, type: .film)
        gilda.iTunesID = "2"
        vm.load([gilda])
        await settle()
        XCTAssertEqual(vm.items.map(\.title), ["Gilda", "Laura"])
        XCTAssertEqual(vm.items[0].id, gilda.id)
        XCTAssertEqual(store.savedItems.map(\.title), ["Laura"])
        XCTAssertTrue(vm.unsavedIDs.isEmpty)
    }

    /// The page then says that the library failed to load. With only what was
    /// added since on it, the rest would seem to have gone.
    func test_failedLoad_showsNoTitlesUntilTryingAgainWorks() async {
        let vm = LibraryViewModel(store: FakeStore())
        vm.loadError = "iCloud didn’t answer."
        vm.add(.sample())
        await settle()
        XCTAssertTrue(vm.page(for: nil, genre: nil).titles.isEmpty)

        let gilda = makeItem(title: "Gilda", year: 1946, type: .film)
        vm.reload = { vm.load([gilda]) }
        vm.retryUnsaved()
        await settle()
        XCTAssertEqual(vm.page(for: nil, genre: nil).titles.map(\.title), ["Gilda", "Laura"])
        XCTAssertTrue(vm.unsavedIDs.isEmpty)
    }
}
