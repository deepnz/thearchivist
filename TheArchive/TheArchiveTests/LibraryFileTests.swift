import XCTest
@testable import TheArchive

@MainActor
final class LibraryFileTests: XCTestCase {

    func test_plainLists_areReadLineByLine() async {
        let entries = LibraryFile.read("""
        # My films
        Laura (1944)
        2. Crouching Tiger, Hidden Dragon (2000)
        1917
        • Columbo, Season 1

        https://www.cheapcharts.com/us/itunes/movies/960891136/Interstellar
        https://itunes.apple.com/us/movie/id1520266716
        960891136
        """)
        XCTAssertEqual(entries, [
            .init(title: "Laura", year: 1944), .init(title: "Crouching Tiger, Hidden Dragon", year: 2000),
            .init(title: "1917"), .init(title: "Columbo, Season 1"),
            .init(storeID: "960891136"), .init(storeID: "1520266716"), .init(storeID: "960891136"),
        ])
    }

    func test_anotherServicesFile_isReadByItsColumns() async {
        let entries = LibraryFile.read("Date,Name,Year,Letterboxd URI\r\n2024-01-01,\"Good, the Bad\"\"\",1966,https://boxd.it/1\r\n")
        XCTAssertEqual(entries, [.init(title: "Good, the Bad\"", year: 1966)])
    }

    func test_semicolonsAndTabs_separateToo() async {
        XCTAssertEqual(LibraryFile.read("Title;Year\nLaura;1944").first?.year, 1944)
        XCTAssertEqual(LibraryFile.read("Year\tTitle\n1944\tLaura").first?.title, "Laura")
    }

    private func item(_ id: String, _ title: String, _ holding: Holding, watched: Bool = false) -> TheArchive.LibraryItem {
        TheArchive.LibraryItem(id: id, catalogID: "MV-0001", iTunesID: "90000000\(id)", title: title, year: 1944, type: .film,
                               artworkURL: "", genres: ["Crime", "Drama"], watched: watched, dateAdded: Date(), holding: holding)
    }

    func test_export_canBeReadBack() async throws {
        let holding = Holding(pricePaid: 9.5, stars: 4, discs: [.uhd, .dvd],
                              lastWatched: Date(timeIntervalSince1970: 1_750_032_000), notes: "Two lines,\n\"quoted\"")
        let items = [item("1", "Laura", holding, watched: true), item("2", "Gilda", Holding(isWanted: true, targetPrice: 5))]
        let file = LibraryFile.export(items, lists: [Watchlist(id: "l", name: "Noir", itemIDs: ["900000001"])], facts: [:])
        let entries = LibraryFile.read("\u{FEFF}" + file)
        XCTAssertEqual(entries, [
            .init(storeID: "900000001", title: "Laura", year: 1944, isWanted: false, holding: holding, watched: true,
                  genres: ["Crime", "Drama"], lists: ["Noir"]),
            .init(storeID: "900000002", title: "Gilda", year: 1944, isWanted: true, holding: Holding(targetPrice: 5),
                  genres: ["Crime", "Drama"]),
        ])
    }

    // MARK: - Importing

    private let clock = TestClock()
    private let search = FakeSearch()
    private lazy var library = LibraryViewModel(store: FakeStore())
    private lazy var lists = WatchlistViewModel(store: FakeStore())

    private func makeImport() -> ImportViewModel {
        library.load([])
        return ImportViewModel(library: library, watchlists: lists, services: search.services,
                               pacer: RequestPacer(now: { self.clock.now }, sleep: { try await self.clock.sleep($0) }))
    }

    func test_import_addsWhatItIsSureOf() async {
        search.answer = { [search] query, _, _ in
            switch query {
            case "Laura": return search.page([("1", "Laura", .film), ("2", "Laura Palmer", .film)])
            case "Columbo, Season 2": return search.page([("3", "Columbo, Season 1", .series), ("4", "Columbo, Season 2", .series)])
            default: return search.page([("5", "Something Else", .film)])
            }
        }
        let vm = makeImport()
        XCTAssertEqual(vm.start("Laura\nColumbo, Season 2\nThe Lost One (1990)", isWanted: true), 3)
        for _ in 0..<5 { await clock.advance(by: 5) }
        XCTAssertEqual(vm.progress, .init(total: 3, done: 3, added: 2, missed: ["The Lost One (1990)"]))
        XCTAssertEqual(library.items.map(\.title), ["Laura", "Columbo, Season 2"])
        XCTAssertTrue(library.items.allSatisfy(\.holding.isWanted))
        XCTAssertFalse(vm.isRunning)
    }

    func test_import_leavesTitlesThatShareAName() async {
        search.answer = { _, _, _ in .init(candidates: [
            .init(storeID: "1", title: "Dune", year: 1984, type: .film), .init(storeID: "2", title: "Dune", year: 2021, type: .film),
        ], more: []) }
        let vm = makeImport()
        vm.start("Dune", isWanted: false)
        await clock.advance(by: 5)
        XCTAssertEqual(vm.progress?.missed, ["Dune"])
    }

    func test_import_ofABackup_restoresEverything() async {
        _ = search.page([("900000001", "Laura", .film)])
        let vm = makeImport()
        let file = LibraryFile.export([item("1", "Laura", Holding(stars: 5), watched: true)],
                                      lists: [Watchlist(id: "l", name: "Noir", itemIDs: ["900000001"])], facts: [:])
        vm.start(file, isWanted: true)
        await clock.advance(by: 5)
        XCTAssertEqual(library.items.first?.holding, Holding(stars: 5), "the file says that it is owned")
        XCTAssertEqual(library.items.first?.watched, true)
        XCTAssertEqual(lists.watchlists.map(\.name), ["Noir"])
        XCTAssertEqual(lists.watchlists.first?.itemIDs, ["900000001"])

        vm.start(file, isWanted: true)
        await clock.advance(by: 5)
        XCTAssertEqual(vm.progress?.known, 1)
        XCTAssertEqual(library.items.count, 1)
    }

    func test_import_goesOnAfterAFailure() async {
        var isDown = true
        search.answer = { [search] query, _, _ in
            if isDown { throw URLError(.notConnectedToInternet) }
            return search.page([("1", "Laura", .film)])
        }
        let vm = makeImport()
        vm.start("Laura", isWanted: false)
        await clock.advance(by: 5)
        XCTAssertEqual(vm.failure, .offline)
        isDown = false
        vm.resume()
        await clock.advance(by: 5)
        XCTAssertEqual(vm.progress?.added, 1)
        XCTAssertNil(vm.failure)
    }

    // MARK: - The phone page

    func test_request_isReadOnceAllOfItIsThere() async {
        let head = "POST /abc/owned?x=1 HTTP/1.1\r\nHost: tv\r\ncontent-length: 6\r\n\r\n"
        XCTAssertNil(HTTPMessage(Data("GET / HT".utf8)))
        XCTAssertNil(HTTPMessage(Data((head + "Lau").utf8)))
        let request = HTTPMessage(Data((head + "Lauré").utf8))
        XCTAssertEqual(request?.path, "/abc/owned")
        XCTAssertEqual(request?.body, "Lauré")
    }

    func test_response_saysHowLongItIs() async {
        let text = String(decoding: HTTPMessage.response(body: "é"), as: UTF8.self)
        XCTAssertTrue(text.contains("Content-Length: 2\r\n"))
        XCTAssertTrue(text.hasSuffix("\r\n\r\né"))
    }
}
