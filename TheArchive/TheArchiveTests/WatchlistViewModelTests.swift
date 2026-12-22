import XCTest
@testable import TheArchive

@MainActor
final class WatchlistViewModelTests: XCTestCase {

    private let store = FakeStore()

    private func makeViewModel(_ lists: Watchlist...) -> WatchlistViewModel {
        let vm = WatchlistViewModel(store: store)
        vm.watchlists = lists
        return vm
    }

    /// The Library page opens a list it makes. One made on a title's page must
    /// not move the Library page to it.
    func test_createList_doesNotOpenIt() async {
        let vm = makeViewModel()
        let created = vm.createList(named: "  Film Noir ", holding: ["111"])
        XCTAssertEqual(created?.name, "Film Noir")
        XCTAssertNil(vm.selectedListID)
        await settle()
        XCTAssertEqual(store.savedLists.map(\.itemIDs), [["111"]])
    }

    func test_createList_ignoresBlankName() {
        let vm = makeViewModel()
        XCTAssertNil(vm.createList(named: "   "))
        XCTAssertTrue(vm.watchlists.isEmpty)
    }

    func test_rename_keepsTitles() {
        let list = Watchlist(id: "a", name: "Noir", itemIDs: ["111"])
        let vm = makeViewModel(list)
        vm.rename(list, to: "Film Noir")
        vm.rename(list, to: "  ")
        XCTAssertEqual(vm.watchlists[0].name, "Film Noir")
        XCTAssertEqual(vm.watchlists[0].itemIDs, ["111"])
    }

    func test_add_skipsTitleAlreadyInList() async {
        let vm = makeViewModel(Watchlist(id: "a", name: "Noir", itemIDs: ["111"]))
        vm.add("111", to: "a")
        await settle()
        XCTAssertTrue(store.savedLists.isEmpty)
        vm.add("222", to: "a")
        vm.take("111", off: "a")
        XCTAssertEqual(vm.watchlists[0].itemIDs, ["222"])
        await settle()
        XCTAssertEqual(store.savedLists.last?.itemIDs, ["222"])
    }

    /// SwiftUI redraws a list's row only when the list compares unequal.
    func test_list_differsOnceItGainsATitle() {
        let list = Watchlist(id: "a", name: "Noir", itemIDs: [])
        var longer = list
        longer.itemIDs = ["111"]
        XCTAssertNotEqual(list, longer)
    }

    /// Quick picks in a row are sent as one more save, holding all of them.
    func test_addsDuringASave_areKept() async {
        let vm = makeViewModel(Watchlist(id: "a", name: "Noir", itemIDs: []))
        store.isHolding = true
        vm.add("111", to: "a")
        await settle()
        vm.add("222", to: "a")
        vm.add("333", to: "a")
        await store.release()
        XCTAssertEqual(vm.watchlists[0].itemIDs, ["111", "222", "333"])
        XCTAssertEqual(store.savedLists.map(\.itemIDs), [["111"], ["111", "222", "333"]])
    }

    /// Both Apple TVs' additions stay, and so do both of their removals.
    func test_merge_keepsChangesFromBothSides() {
        XCTAssertEqual(Watchlist.merge(["1", "2", "3"], with: ["1", "2", "4"], since: ["1", "2"]),
                       ["1", "2", "4", "3"])
        XCTAssertEqual(Watchlist.merge(["2"], with: ["1", "2", "4"], since: ["1", "2"]), ["2", "4"])
        XCTAssertEqual(Watchlist.merge(["1", "2"], with: ["2"], since: ["1", "2"]), ["2"])
        XCTAssertEqual(Watchlist.merge(["1", "3"], with: ["1", "2"], since: []), ["1", "2", "3"])
    }

    func test_pruneStale_savesOnlyListsThatChange() async {
        let vm = makeViewModel(Watchlist(id: "a", name: "Noir", itemIDs: ["1", "gone"]),
                               Watchlist(id: "b", name: "Westerns", itemIDs: ["1"]))
        vm.pruneStale(liveITunesIDs: ["1"])
        await settle()
        XCTAssertEqual(vm.watchlists.map(\.itemIDs), [["1"], ["1"]])
        XCTAssertEqual(store.savedLists.map(\.id), ["a"])
    }

    /// A genre picked in one list must not narrow the next.
    func test_selectingAnotherList_clearsGenre() {
        let vm = makeViewModel()
        vm.selectedListID = "a"
        vm.selectedGenre = "Crime"
        vm.selectedListID = "a"
        XCTAssertEqual(vm.selectedGenre, "Crime")
        vm.selectedListID = "b"
        XCTAssertNil(vm.selectedGenre)
    }

    /// Deleting the list on screen returns the page to the library.
    func test_remove_selectedList_returnsToLibrary() {
        let noir = Watchlist(id: "a", name: "Noir", itemIDs: [])
        let vm = makeViewModel(noir, Watchlist(id: "b", name: "Westerns", itemIDs: []))
        vm.selectedListID = "a"
        vm.remove(noir)
        XCTAssertNil(vm.selectedListID)
        XCTAssertEqual(vm.watchlists.map(\.id), ["b"])
    }

    /// A list the store could not delete is still there, in the same place.
    func test_removeThatFails_bringsTheListBack() async {
        let vm = makeViewModel()
        vm.createList(named: "Noir")
        vm.createList(named: "Westerns")
        await settle()
        store.isOffline = true
        vm.remove(vm.watchlists[0])
        XCTAssertEqual(vm.watchlists.map(\.name), ["Westerns"])
        await settle()
        XCTAssertEqual(vm.watchlists.map(\.name), ["Noir", "Westerns"])
        XCTAssertEqual(vm.removalFailure?.name, "Noir")
    }

    func test_remove_otherList_keepsSelection() {
        let westerns = Watchlist(id: "b", name: "Westerns", itemIDs: [])
        let vm = makeViewModel(Watchlist(id: "a", name: "Noir", itemIDs: []), westerns)
        vm.selectedListID = "a"
        vm.remove(westerns)
        XCTAssertEqual(vm.selectedListID, "a")
    }
}
