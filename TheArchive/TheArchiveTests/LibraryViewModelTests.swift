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

    func test_scope_noList_returnsEveryTitle() {
        let items = [
            makeItem(title: "Laura", year: 1944, type: MediaType.film),
            makeItem(title: "Twin Peaks", year: 1990, type: MediaType.series),
        ]
        XCTAssertEqual(LibraryViewModel.scope(items, to: nil).count, 2)
    }

    /// A watchlist can hold an ID whose title has since left the library.
    func test_scope_list_returnsOnlyItsTitles() {
        let laura = makeItem(title: "Laura", year: 1944, type: MediaType.film)
        let gilda = makeItem(title: "Gilda", year: 1946, type: MediaType.film)
        let list = Watchlist(id: "w1", name: "Noir", itemIDs: [gilda.iTunesID, "gone"])
        XCTAssertEqual(LibraryViewModel.scope([laura, gilda], to: list).map(\.title), ["Gilda"])
    }

    /// The page offers only the genres of the titles it is showing.
    @MainActor
    func test_visibleItemsAndPills_followTheList() {
        let vm = LibraryViewModel()
        let laura = makeItem(title: "Laura", year: 1944, type: MediaType.film, genres: ["Mystery"])
        let gilda = makeItem(title: "Gilda", year: 1946, type: MediaType.film, genres: ["Drama"])
        let peaks = makeItem(title: "Twin Peaks", year: 1990, type: MediaType.series, genres: ["Crime"])
        vm.items = [laura, gilda, peaks]
        let list = Watchlist(id: "w1", name: "Noir", itemIDs: [laura.iTunesID, gilda.iTunesID])

        XCTAssertEqual(vm.visibleItems(in: nil).map(\.title), ["Gilda", "Laura", "Twin Peaks"])
        XCTAssertEqual(vm.visibleItems(in: list).map(\.title), ["Gilda", "Laura"])
        XCTAssertEqual(vm.genrePills(in: list), ["Drama", "Mystery"])

        vm.typeFilter = .series
        XCTAssertTrue(vm.visibleItems(in: list).isEmpty)
    }
}
