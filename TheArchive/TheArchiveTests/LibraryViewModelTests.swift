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
        let vm = LibraryViewModel()
        let laura = makeItem(title: "Laura", year: 1944, type: MediaType.film, genres: ["Mystery"])
        let gilda = makeItem(title: "Gilda", year: 1946, type: MediaType.film, genres: ["Drama"])
        let peaks = makeItem(title: "Twin Peaks", year: 1990, type: MediaType.series, genres: ["Crime"])
        vm.items = [laura, gilda, peaks]
        vm.typeFilter = .series
        let list = Watchlist(id: "w1", name: "Weekend", itemIDs: [peaks.iTunesID, gilda.iTunesID])

        XCTAssertEqual(vm.page(for: nil, genre: nil).titles.map(\.title), ["Twin Peaks"])
        XCTAssertEqual(vm.page(for: list, genre: nil).titles.map(\.title), ["Gilda", "Twin Peaks"])
        XCTAssertEqual(vm.page(for: list, genre: nil).genres, ["Crime", "Drama"])
    }

    /// A chosen genre can be missing from the next section. Applying it there
    /// would empty the grid with no pill to clear it.
    @MainActor
    func test_page_ignoresGenreTheSectionLacks() {
        let vm = LibraryViewModel()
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
}
