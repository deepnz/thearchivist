import XCTest
import CloudKit
@testable import TheArchive

final class ModelTests: XCTestCase {

    func test_libraryItem_roundtrip_film() {
        let item = LibraryItem(
            id: UUID().uuidString,
            catalogID: "MV-0001",
            iTunesID: "12345",
            title: "Inception",
            year: 2010,
            type: .film,
            artworkURL: "https://example.com/art.jpg",
            genres: ["Sci-Fi"],
            watched: false,
            dateAdded: Date(timeIntervalSince1970: 0)
        )
        let record = item.toCKRecord()
        let restored = LibraryItem(record: record)
        XCTAssertNotNil(restored)
        XCTAssertEqual(restored?.title, "Inception")
        XCTAssertEqual(restored?.iTunesID, "12345")
        XCTAssertEqual(restored?.type, .film)
        XCTAssertEqual(restored?.genres, ["Sci-Fi"])
        XCTAssertEqual(restored?.watched, false)
    }

    func test_libraryItem_roundtrip_series() {
        let item = LibraryItem(
            id: UUID().uuidString,
            catalogID: "SV-0001",
            iTunesID: "67890",
            title: "Breaking Bad",
            year: 2008,
            type: .series,
            artworkURL: "",
            genres: [],
            watched: true,
            dateAdded: Date(timeIntervalSince1970: 0)
        )
        let record = item.toCKRecord()
        let restored = LibraryItem(record: record)
        XCTAssertEqual(restored?.type, .series)
        XCTAssertEqual(restored?.watched, true)
    }

    func test_watchlist_roundtrip() {
        let list = Watchlist(id: UUID().uuidString, name: "Weekend", itemIDs: ["111", "222"])
        let record = list.toCKRecord()
        let restored = Watchlist(record: record)
        XCTAssertEqual(restored?.name, "Weekend")
        XCTAssertEqual(restored?.itemIDs, ["111", "222"])
    }

    /// A title added before the app had its own words for the store's genres
    /// gets them, and keeps the tags someone chose.
    func test_libraryItem_fromARecord_hasTheAppsOwnTags() {
        let record = makeFilm(genres: ["Action & Adventure", "Adventure", "Heist"]).toCKRecord()
        XCTAssertEqual(LibraryItem(record: record)?.genres, ["Action", "Adventure", "Heist"])
    }

    // MARK: - Changes from two Apple TVs

    private func makeFilm(genres: [String] = ["Drama"], watched: Bool = false) -> TheArchive.LibraryItem {
        LibraryItem(id: "a", catalogID: "MV-0001", iTunesID: "1", title: "Topkapi", year: 1964,
                    type: .film, artworkURL: "", genres: genres, watched: watched,
                    dateAdded: Date(timeIntervalSince1970: 0))
    }

    func test_libraryItem_rebased_keepsWhatEachSideChanged() {
        let stored = makeFilm(genres: ["Drama", "Heist"])
        XCTAssertEqual(makeFilm(watched: true).rebased(onto: stored, since: makeFilm()),
                       makeFilm(genres: ["Drama", "Heist"], watched: true))
        // Where both changed the same thing, the change made here is the later.
        XCTAssertEqual(makeFilm(genres: ["Comedy"]).rebased(onto: stored, since: makeFilm()).genres, ["Comedy"])
        XCTAssertEqual(makeFilm().rebased(onto: stored, since: nil).genres, ["Drama"])
    }

    /// Titles added on either side stay, and titles removed on either are out.
    func test_watchlist_rebased_keepsWhatEachSideChanged() {
        func list(_ itemIDs: [String], name: String = "Noir") -> Watchlist {
            Watchlist(id: "a", name: name, itemIDs: itemIDs)
        }
        let base = list(["1", "2"])
        XCTAssertEqual(list(["1", "2", "3"]).rebased(onto: list(["1", "2", "4"]), since: base),
                       list(["1", "2", "4", "3"]))
        XCTAssertEqual(list(["2"]).rebased(onto: list(["1", "2", "4"]), since: base), list(["2", "4"]))
        XCTAssertEqual(base.rebased(onto: list(["2"]), since: base), list(["2"]))
        XCTAssertEqual(list(["1", "3"]).rebased(onto: list(["1", "2"]), since: nil), list(["1", "2", "3"]))

        let renamed = list(["1", "2"], name: "Film Noir")
        let longer = list(["1", "2", "3"])
        let both = list(["1", "2", "3"], name: "Film Noir")
        XCTAssertEqual(longer.rebased(onto: renamed, since: base), both)
        XCTAssertEqual(renamed.rebased(onto: longer, since: base), both)
    }
}
