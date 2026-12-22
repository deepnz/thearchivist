import XCTest
@testable import TheArchive

@MainActor
final class WatchlistViewModelTests: XCTestCase {

    private func makeItem(iTunesID: String) -> TheArchive.LibraryItem {
        TheArchive.LibraryItem(id: UUID().uuidString, catalogID: "MV-0001", iTunesID: iTunesID,
                               title: "Laura", year: 1944, type: .film, artworkURL: "",
                               genres: [], watched: false, dateAdded: Date())
    }

    private func makeViewModel(_ lists: Watchlist...) -> WatchlistViewModel {
        let vm = WatchlistViewModel()
        vm.watchlists = lists
        return vm
    }

    /// The page should open a new list straight away, ready for titles.
    func test_createList_selectsIt() {
        let vm = makeViewModel()
        let created = vm.createList(named: "  Film Noir ")
        XCTAssertEqual(created?.name, "Film Noir")
        XCTAssertEqual(vm.selectedList?.id, created?.id)
    }

    func test_createList_ignoresBlankName() {
        let vm = makeViewModel()
        XCTAssertNil(vm.createList(named: "   "))
        XCTAssertTrue(vm.watchlists.isEmpty)
    }

    func test_rename_keepsTitles() {
        let list = Watchlist(id: "a", name: "Noir", itemIDs: ["111"])
        let vm = makeViewModel(list)
        let renamed = vm.rename(list, to: "Film Noir")
        XCTAssertEqual(renamed?.name, "Film Noir")
        XCTAssertEqual(vm.watchlists[0].name, "Film Noir")
        XCTAssertEqual(vm.watchlists[0].itemIDs, ["111"])
    }

    func test_add_skipsTitleAlreadyInList() {
        let list = Watchlist(id: "a", name: "Noir", itemIDs: ["111"])
        let vm = makeViewModel(list)
        XCTAssertNil(vm.add(makeItem(iTunesID: "111"), to: list))
        XCTAssertEqual(vm.add(makeItem(iTunesID: "222"), to: list)?.itemIDs, ["111", "222"])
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

    func test_remove_otherList_keepsSelection() {
        let westerns = Watchlist(id: "b", name: "Westerns", itemIDs: [])
        let vm = makeViewModel(Watchlist(id: "a", name: "Noir", itemIDs: []), westerns)
        vm.selectedListID = "a"
        vm.remove(westerns)
        XCTAssertEqual(vm.selectedListID, "a")
    }
}
