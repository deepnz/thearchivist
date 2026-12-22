import XCTest
@testable import TheArchive

/// The flows on a title's page: adding from Search to the library and to
/// watchlists, and taking away again.
@MainActor
final class TitleActionsTests: XCTestCase {

    private let store = FakeStore()
    private lazy var library: LibraryViewModel = {
        let library = LibraryViewModel(store: store)
        library.load([])
        return library
    }()
    private lazy var watchlists = WatchlistViewModel(store: store)

    private func actions(_ title: iTunesResult = .sample()) -> TitleActions {
        TitleActions(title: title, library: library, watchlists: watchlists)
    }

    private func makeList(_ name: String) -> Watchlist {
        watchlists.createList(named: name)!
    }

    func test_addToLibrary() async {
        XCTAssertEqual(actions().addToLibrary(), "Added to your library.")
        await settle()
        XCTAssertEqual(library.items.map(\.title), ["Laura"])
        XCTAssertEqual(store.savedItems.last?.catalogID, "MV-0001")
    }

    /// One press on a list files the title in both places.
    func test_choosingAList_addsToTheLibraryToo() async {
        let noir = makeList("Film Noir")
        let actions = actions()
        XCTAssertEqual(actions.hint(for: noir), "Adds it to “Film Noir” and to your library.")
        XCTAssertEqual(actions.toggle(noir), "Added to your library and to “Film Noir”.")
        await settle()
        XCTAssertEqual(library.items.count, 1)
        XCTAssertEqual(watchlists.watchlists[0].itemIDs, ["1"])
        XCTAssertEqual(store.savedLists.last?.itemIDs, ["1"])
    }

    func test_choosingAListAgain_takesTheTitleOffOnly() async {
        _ = makeList("Film Noir")
        let actions = actions()
        _ = actions.toggle(watchlists.watchlists[0])
        XCTAssertEqual(actions.hint(for: watchlists.watchlists[0]), "Takes it off “Film Noir”.")
        XCTAssertEqual(actions.toggle(watchlists.watchlists[0]),
                       "Taken off “Film Noir”. It is still in your library.")
        XCTAssertEqual(watchlists.watchlists[0].itemIDs, [])
        XCTAssertEqual(library.items.count, 1)
    }

    func test_newList_startsWithTheTitle() {
        XCTAssertEqual(actions().createList(named: " Film Noir "), "Added to your library and to “Film Noir”.")
        XCTAssertEqual(watchlists.watchlists.map(\.name), ["Film Noir"])
        XCTAssertEqual(watchlists.watchlists[0].itemIDs, ["1"])
        XCTAssertEqual(library.items.count, 1)
        XCTAssertNil(watchlists.selectedListID, "the Library page underneath stays where it was")
    }

    /// Cancelling the name must not add anything.
    func test_newList_withoutAName_doesNothing() {
        XCTAssertNil(actions().createList(named: "  "))
        XCTAssertTrue(library.items.isEmpty)
        XCTAssertTrue(watchlists.watchlists.isEmpty)
    }

    func test_markWatched_addsASearchResult() {
        let actions = actions()
        XCTAssertEqual(actions.toggleWatched(), "Added to your library, marked watched.")
        XCTAssertEqual(actions.item?.watched, true)
        XCTAssertEqual(actions.toggleWatched(), "Marked unwatched.")
        XCTAssertEqual(actions.item?.watched, false)
    }

    func test_remove_leavesEveryList() async {
        _ = makeList("Film Noir")
        _ = makeList("Rainy Sundays")
        _ = makeList("Westerns")
        let actions = actions()
        _ = actions.addToLibrary()
        XCTAssertEqual(actions.removalQuestion, "“Laura” will leave your library.")
        _ = actions.toggle(watchlists.watchlists[0])
        XCTAssertEqual(actions.removalQuestion, "“Laura” will leave your library and “Film Noir”.")
        _ = actions.toggle(watchlists.watchlists[1])
        await settle()
        // Whether a comma comes before "and" depends on the region.
        XCTAssertTrue(actions.removalQuestion.hasPrefix("“Laura” will leave your library, “Film Noir”"))
        XCTAssertTrue(actions.removalQuestion.hasSuffix(" and “Rainy Sundays”."))

        _ = actions.removeFromLibrary()
        await settle()
        XCTAssertTrue(library.items.isEmpty)
        XCTAssertTrue(watchlists.lists(containing: "1").isEmpty)
        XCTAssertEqual(store.deletedItemIDs, ["1"])
    }

    /// A title that could not be deleted is still in iCloud, so it comes back,
    /// on the lists it was on.
    func test_removeThatFails_putsEverythingBack() async {
        _ = makeList("Film Noir")
        let actions = actions()
        _ = actions.toggle(watchlists.watchlists[0])
        await settle()

        store.isOffline = true
        _ = actions.removeFromLibrary()
        XCTAssertNil(actions.item)
        await settle()
        XCTAssertNotNil(actions.item)
        XCTAssertEqual(watchlists.watchlists[0].itemIDs, ["1"])
        XCTAssertEqual(library.removalFailure?.title, "Laura")
    }

    func test_genres() {
        let actions = actions(.sample(genre: "Drama"))
        _ = actions.addToLibrary()
        actions.toggle(genre: "Mystery")
        actions.toggle(genre: "Drama")
        XCTAssertEqual(actions.item?.genres, ["Mystery"])

        actions.add(genre: " Heist ", known: ["Comedy"])
        actions.add(genre: "comedy", known: ["Comedy"])
        actions.add(genre: "mystery", known: [])
        actions.add(genre: "  ", known: [])
        XCTAssertEqual(actions.item?.genres, ["Mystery", "Heist", "Comedy"])
    }
}
