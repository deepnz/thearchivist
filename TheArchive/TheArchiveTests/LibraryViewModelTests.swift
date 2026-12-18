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
}
