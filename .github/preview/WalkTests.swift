import UIKit
import XCTest

/// Temporary: walks the app with the remote on sample data, logging where focus
/// lands after each press and saving screenshots. Run by tvos-preview.yml.
@MainActor
final class WalkTests: XCTestCase {

    private let bundleID = "deepak-nalla.TheArchive"
    private let shots = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SHOT_DIR"] ?? "/tmp/shots")
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
    }

    // MARK: - Walks

    /// Finds out how the system search screen behaves in a test.
    func test01_probe() throws {
        try launch()
        snap("01-landing")
        openSearchTab()
        snap("02-search")
        press(.down)
        snap("03-search-down")
        dump()
        type("batman")
        settle(3)
        trace("typed")
        snap("04-typed")
        dump()
        press(.down)
        snap("05-first-result")
        press(.right, times: 3)
        press(.down)
        snap("06-second-row")
        press(.up)
        press(.select)
        snap("07-title")
        press(.down)
        snap("08-title-down")
        press(.select)
        snap("09-title-listed")
        press(.down, until: "New List")
        press(.select)
        snap("10-keyboard")
        dump()
        type("Gotham")
        snap("11-keyboard-typed")
        press(.menu)
        snap("12-after-keyboard-back")
        press(.menu)
        snap("13-back-in-results")
        press(.menu)
        trace("menu from results")
        snap("14-menu-from-results")
    }

    /// Files search results: on a list, on a new list, and in the library only.
    func test02_fileFromSearch() throws {
        try launch()
        openSearchTab()
        press(.down)
        type("batman")
        settle(3)
        press(.down)
        expect("Batman", "down from the keyboard lands on the best match")
        press(.right, times: 2)
        let card = focusedName
        press(.select)
        expect("Add to Library", "a new title starts on Add to Library")
        press(.down)
        expect("Film Noir", "down reaches the first watchlist")
        press(.select)
        snap("21-on-a-list")
        press(.down, times: 2)
        press(.select)
        snap("22-on-two-lists")
        printStore("one title, on two lists")
        press(.up, times: 3)
        expect("In Your Library", "up returns to the library button")
        press(.menu)
        expect(card, "back returns to the same result")
        snap("23-back-in-results")

        press(.right)
        press(.select)
        press(.select)
        expect("In Your Library", "a press adds it, and focus stays")
        snap("24-added")
        press(.down, until: "New List")
        press(.select)
        settle(1)
        type("Gotham Nights")
        type("\n")
        settle(1.5)
        expect("New List", "naming a list returns to New List")
        snap("25-new-list")
        press(.menu)
        settle(1)
        expect("Batman Forever", "back returns to the result")
        snap("26-letters-are-back")
        press(.up)
        expect("Keyboard", "up from the results is the keyboard")
        snap("27-up-from-the-results")
        press(.down)
        expect("Batman Forever", "down returns to the result")

        press(.right)
        press(.select)
        press(.left)
        expect("Open in Apple TV", "left of the panel is Open in Apple TV")
        snap("28-left-of-the-panel")
        press(.right, times: 2)
        expect("Add to Library", "right returns to the panel")
        press(.menu)
        printStore("two titles")
        press(.menu)
        trace("back from the results")
        press(.menu)
        trace("back again")
        snap("29-out-of-search")
    }

    /// A row that goes on: more titles arrive before focus reaches its end.
    func test03_searchPaging() throws {
        try launch()
        openSearchTab()
        press(.down)
        type("batman")
        settle(3)
        press(.down)
        press(.right, times: 12)
        snap("31-page-one")
        press(.right, times: 12)
        snap("32-page-two")
        press(.right, times: 24)
        expect("Lost Case 25", "the row runs to its last title")
        snap("33-row-end")
        press(.down)
        trace("down from the far end of the films")
        snap("34-down-from-the-end")
        press(.up)
        press(.menu)
        trace("back from the end of a row")
        snap("35-back-from-the-end")
    }

    /// What Search says when there is nothing to show.
    func test04_searchMessages() throws {
        try launch()
        openSearchTab()
        press(.down)
        snap("41-search-start")
        for (i, query) in ["zz", "down", "busy", "offline"].enumerated() {
            type(query)
            settle(5)
            snap("4\(i + 2)-\(query)")
            press(.down)
            trace("down on \(query)")
            press(.up)
            erase(query.count)
        }
        type("batman")
        settle(3)
        snap("46-search-recovered")
    }

    /// From an empty list, to Search, to a title on that list.
    func test05_searchForAList() throws {
        try launch()
        press(.left, until: "To Watch Next", then: .down)
        snap("51-empty-list")
        press(.right)
        expect("Add Titles", "right of an empty list is its Add Titles button")
        press(.select)
        settle(1)
        snap("52-add-titles")
        press(.up)
        expect("Done", "up from the grid is Done")
        press(.left)
        expect("Search Apple TV", "left of Done is Search Apple TV")
        press(.select)
        settle(1.5)
        trace("in Search")
        snap("53-search-for-a-list")
        press(.down)
        type("batman")
        settle(3)
        press(.down)
        press(.select)
        expect("To Watch Next", "the page starts on the list someone came from")
        snap("54-title-for-a-list")
        press(.select)
        snap("55-title-on-the-list")
        press(.menu)
        press(.menu)
        press(.menu)
        trace("on the way back")
        press(.up, times: 2)
        press(.left)
        snap("56-library-again")
        press(.down)
        expect("Batman", "the list now shows the title")
        printStore("To Watch Next has one title")
    }

    /// Picks titles for a list, and takes one back.
    func test06_addTitles() throws {
        try launch()
        press(.left, until: "Film Noir", then: .down)
        press(.right)
        let first = focusedName
        press(.up, until: "Add Titles")
        press(.select)
        settle(1)
        expect("12 Angry Men", "focus starts on the first title")
        press(.select)
        press(.right)
        press(.select)
        press(.right)
        press(.select)
        snap("61-three-picked")
        press(.select)
        snap("62-one-taken-back")
        press(.down, times: 2)
        snap("63-further-down")
        press(.up, until: "Done")
        press(.select)
        settle(1)
        trace("after Done; the list started with \(first)")
        snap("64-list-with-more")
        printStore("Film Noir has eight titles")
    }

    /// A new list, from the sidebar, filled without leaving it.
    func test07_newList() throws {
        try launch()
        press(.left, until: "New List", then: .down)
        press(.select)
        settle(1)
        snap("71-name-the-list")
        type("Desert Island")
        snap("72-name-typed")
        type("\n")
        settle(1.5)
        expect("Add Titles", "a new list goes on to its Add Titles button")
        snap("73-new-list")
        press(.select)
        settle(1)
        press(.select)
        press(.right)
        press(.select)
        press(.menu)
        settle(1)
        expect("12 Angry Men", "back lands on the list's first title")
        snap("74-filled")
        press(.left)
        expect("Desert Island", "left is the list in the sidebar")
        printStore("Desert Island has two titles")

        // Back on the keyboard makes nothing.
        press(.down)
        press(.select)
        settle(1)
        press(.menu)
        settle(1)
        expect("New List", "back on the keyboard returns to New List")
        printStore("still six lists")
    }

    /// Everything on a title's page, opened from the Library.
    func test08_titleFromLibrary() throws {
        try launch()
        press(.right)
        press(.right)
        let opened = focusedName
        press(.select)
        settle(1)
        expect("Open in Apple TV", "a title in the library starts on Open in Apple TV")
        snap("81-title-page")
        press(.right)
        press(.select)
        snap("82-watched")
        press(.down)
        trace("down from Mark Watched")
        press(.left, times: 3)
        press(.right)
        press(.select)
        snap("83-genre")
        press(.down, times: 3)
        press(.right, times: 6)
        snap("84-add-genre")
        press(.up, times: 4)
        press(.right, until: "Film Noir")
        press(.select)
        snap("85-on-a-list")
        press(.up)
        expect("In Your Library", "up from the lists is the library button")
        press(.select)
        settle(1)
        snap("86-remove-asks")
        press(.menu)
        settle(1)
        expect("In Your Library", "cancelling returns to the button")
        press(.select)
        settle(1)
        press(.up, until: "Remove")
        press(.select)
        settle(1.5)
        trace("after removing \(opened)")
        snap("87-after-removing")
        printStore("17 titles")
    }

    /// Taking a title off the list that is open.
    func test09_takeOffTheOpenList() throws {
        try launch()
        press(.left, until: "Film Noir", then: .down)
        press(.right)
        press(.right)
        let taken = focusedName
        press(.select)
        settle(1)
        press(.right, until: "Film Noir")
        press(.select)
        snap("91-taken-off")
        press(.menu)
        settle(1)
        trace("after taking \(taken) off")
        snap("92-next-title")
        press(.left)
        expect("Film Noir", "left is still the open list")
    }

    /// A few hundred titles: scrolling, and the way back up.
    func test10_longLibrary() throws {
        try launch(Self.library(of: 240))
        trace("landed")
        press(.down, times: 14)
        snap("101-deep")
        let deep = focusedName
        press(.up)
        press(.menu)
        settle(1)
        expect("A Title 001", "back goes to the top of the grid first")
        snap("102-top")
        press(.menu)
        settle(1)
        trace("back again")
        snap("103-tab-bar")
        press(.down)
        trace("down from the tab bar, after \(deep)")
        press(.down, times: 6)
        press(.left, until: "All Titles")
        press(.right)
        trace("right from the sidebar, after six rows")
        snap("104-from-the-sidebar")
    }

    /// Renaming and deleting a list.
    func test11_renameAndDelete() throws {
        try launch()
        press(.left, until: "Weekend Picks", then: .down)
        press(.right)
        press(.up, until: "Add Titles")
        press(.right)
        expect("Rename", "Rename is next to Add Titles")
        press(.select)
        settle(1)
        snap("111-rename")
        erase(13)
        type("Friday Night\n")
        settle(1.5)
        expect("Rename", "focus is still on Rename")
        snap("112-renamed")
        press(.right)
        press(.select)
        settle(1)
        snap("113-delete-asks")
        press(.up, until: "Delete")
        press(.select)
        settle(1.5)
        trace("after deleting")
        snap("114-deleted")
        printStore("four lists")
    }

    /// Every way round the Library page.
    func test12_libraryPage() throws {
        try launch()
        expectFocus("landing")
        snap("121-landing")
        press(.up)
        trace("up from the first row")
        snap("122-genres")
        press(.right, times: 2)
        snap("123-genre-chosen")
        press(.down)
        trace("down into the filtered grid")
        press(.up)
        press(.left, times: 2)
        press(.up)
        trace("up from the genres")
        press(.select)
        settle(1)
        snap("124-sort")
        press(.menu)
        press(.up)
        trace("tab bar")
        press(.down)
        trace("down from the tab bar")
        press(.left)
        trace("the sidebar")
        press(.down)
        snap("125-films")
        press(.down)
        snap("126-tv-shows")
        press(.down)
        snap("127-first-list")
        press(.right)
        trace("right from the first list")
        press(.up)
        press(.up)
        trace("up into the list's buttons")
        snap("128-list-buttons")
    }

    /// A library with nothing in it.
    func test13_emptyLibrary() throws {
        try launch(nil)
        expect("Search Apple TV", "an empty library starts on its Search button")
        snap("131-empty")
        press(.select)
        settle(1.5)
        trace("in Search")
        press(.down)
        type("batman")
        settle(3)
        press(.down)
        press(.select)
        settle(1)
        snap("132-no-lists")
        press(.select)
        press(.menu)
        press(.menu)
        press(.menu)
        press(.up, times: 2)
        press(.left)
        press(.down)
        snap("133-one-title")
        printStore("one title")
    }

    /// The real search services, for how it looks with real artwork.
    func test14_live() throws {
        try launch(Self.sample, "-live")
        openSearchTab()
        press(.down)
        type("star wars")
        settle(9)
        snap("141-live-star-wars")
        press(.down)
        press(.right)
        snap("142-live-results")
        press(.select)
        settle(3)
        snap("143-live-title")
        press(.down)
        press(.select)
        snap("144-live-listed")
        press(.menu)
        press(.down)
        press(.select)
        settle(3)
        snap("145-live-show")
        press(.menu)
        press(.menu)
        trace("after two backs")
        erase(9)
        type("the office")
        settle(12)
        snap("146-live-the-office")
    }

    private func openSearchTab() {
        press(.up, until: "Library")
        press(.right)
        settle(1)
        trace("Search tab")
    }

    private func dump() {
        for line in app.debugDescription.split(separator: "\n").prefix(160) { print("TRACE | \(line)") }
    }

    /// Types with the hardware keyboard, wherever the insertion point is. The
    /// search field is still there behind the keyboard that names a list.
    private func type(_ text: String) {
        let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.searchFields.firstMatch
        print("TRACE typing into \(field.exists ? String(describing: field.elementType.rawValue) : "nothing")")
        if field.exists { field.typeText(text) } else { app.typeText(text) }
    }

    private func erase(_ count: Int) {
        type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count))
    }

    private func settle(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    // MARK: - Checks

    private func expect(_ text: String, _ what: String) {
        let label = focusedLabel
        let isRight = label.contains(text)
        print("TRACE \(isRight ? "OK  " : "FAIL") \(what): focus is '\(label)'\(isRight ? "" : ", not '\(text)'")")
        XCTAssertTrue(isRight, "\(what): focus is '\(label)', not '\(text)'")
    }

    private func expectFocus(_ what: String) {
        print("TRACE \(focusedLabel.isEmpty ? "FAIL" : "OK  ") \(what): focus is '\(focusedLabel)'")
        XCTAssertFalse(focusedLabel.isEmpty, "\(what): nothing has focus")
    }

    /// The title at the front of a card's label.
    private var focusedName: String {
        String(focusedLabel.split(separator: ",").first ?? "")
    }

    // MARK: - Remote

    private func press(_ button: XCUIRemote.Button, times: Int = 1) {
        for _ in 0..<times {
            XCUIRemote.shared.press(button)
            Thread.sleep(forTimeInterval: 0.7)
        }
        let names: [XCUIRemote.Button: String] = [.up: "up", .down: "down", .left: "left", .right: "right",
                                                  .select: "select", .menu: "menu", .home: "home"]
        trace("\(names[button] ?? "?") x\(times)")
    }

    /// Presses until the label in focus contains `text`.
    private func press(_ button: XCUIRemote.Button, until text: String) {
        for _ in 0..<12 where !focusedLabel.contains(text) { press(button) }
    }

    /// One press to get to a column, then on through it.
    private func press(_ button: XCUIRemote.Button, until text: String, then next: XCUIRemote.Button) {
        press(button)
        press(next, until: text)
    }

    private var focused: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    }

    /// A text field reports its prompt as a placeholder, not a label.
    private var focusedLabel: String {
        guard focused.exists else { return "" }
        return [focused.label, focused.placeholderValue ?? ""].joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    private func trace(_ step: String) {
        let focus = focused
        let described = focus.exists
            ? "'\(focusedLabel)' (\(focus.elementType.rawValue)) at \(Int(focus.frame.midX)),\(Int(focus.frame.midY))"
            : "nothing"
        let selected = app.buttons.matching(NSPredicate(format: "selected == true"))
            .allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        let score = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ films?, [0-9]+ TV shows?")).firstMatch
        print("TRACE \(name) \(step) -> focus \(described); selected [\(selected)]; score \(score.exists ? score.label : "none")")
    }

    private func snap(_ file: String) {
        Thread.sleep(forTimeInterval: 0.8)
        let image = XCUIScreen.main.screenshot().image
        try? image.jpegData(compressionQuality: 0.85)?
            .write(to: shots.appendingPathComponent("\(file).jpg"))
        print("TRACE \(name) screenshot \(file) \(Int(image.size.width * image.scale))x\(Int(image.size.height * image.scale))")
    }

    // MARK: - Launch and sample data

    private func launch(_ library: Data? = WalkTests.sample, _ arguments: String...) throws {
        app = XCUIApplication()
        app.launch()
        settle(2)
        app.terminate()
        try store().map { try write(library, to: $0) } ?? XCTFail("No container for \(bundleID)")

        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        settle(4)
        trace("launch \(arguments.joined(separator: " "))")
    }

    /// The simulator's local store, in the app's container.
    private func store() throws -> URL? {
        let apps = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        for dir in try FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil) {
            let meta = dir.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard NSDictionary(contentsOf: meta)?["MCMMetadataIdentifier"] as? String == bundleID else { continue }
            let documents = dir.appendingPathComponent("Documents")
            try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
            return documents.appendingPathComponent("sim-dev-store.json")
        }
        return nil
    }

    /// Fills the store, or removes it for an empty library.
    private func write(_ library: Data?, to file: URL) throws {
        if let library {
            try library.write(to: file)
        } else {
            try? FileManager.default.removeItem(at: file)
        }
        print("TRACE seeded \(library?.count ?? 0) bytes")
    }

    /// What the app has saved, to compare with what the screen said.
    private func printStore(_ expected: String) {
        guard let file = try? store(), let data = try? Data(contentsOf: file),
              let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = saved["items"] as? [[String: Any]], let lists = saved["lists"] as? [[String: Any]]
        else { return print("TRACE STORE unreadable; expected \(expected)") }
        let new = items.suffix(3).map { item -> String in
            let number = item["catalogID"] as? String ?? "-"
            let title = item["title"] as? String ?? "?"
            let watched = item["watched"] as? Bool ?? false
            let genres = (item["genres"] as? [String] ?? []).joined(separator: "/")
            return "\(number) \(title) \(watched ? "watched" : "unwatched") \(genres)"
        }
        let onLists = lists.map { list -> String in
            let name = list["name"] as? String ?? "?"
            let ids = (list["itemIDs"] as? [String] ?? []).joined(separator: " ")
            return "\(name): \(ids)"
        }
        print("TRACE STORE expected \(expected). \(items.count) titles, last \(new); \(lists.count) lists \(onLists)")
    }

    /// Titles that sort in the order they are numbered.
    private static func library(of count: Int) -> Data {
        let genres = ["Drama", "Crime", "Comedy", "Horror"]
        var items: [[String: Any]] = []
        for i in 1...count {
            var item: [String: Any] = [:]
            item["id"] = "item-\(i)"
            item["catalogID"] = String(format: "MV-%04d", i)
            item["iTunesID"] = "\(i)"
            item["title"] = String(format: "A Title %03d", i)
            item["artworkURL"] = ""
            item["type"] = i % 6 == 0 ? "series" : "film"
            item["year"] = 1940 + i % 80
            item["genres"] = [genres[i % 4]]
            item["watched"] = i % 5 == 2
            item["dateAdded"] = 800_000_000.0 + Double(i) * 86_400
            items.append(item)
        }
        let store: [String: Any] = ["items": items, "lists": [[String: Any]]()]
        return try! JSONSerialization.data(withJSONObject: store)
    }

    private static let sample: Data = {
        typealias Title = (id: String, catalog: String, title: String, year: Int, type: String, genres: [String])
        let titles: [Title] = [
            ("1", "MV-0001", "12 Angry Men", 1957, "film", ["Drama", "Crime"]),
            ("2", "MV-0002", "Bicycle Thieves", 1948, "film", ["Drama"]),
            ("3", "MV-0003", "Casablanca", 1942, "film", ["Drama", "Romance"]),
            ("4", "MV-0004", "Citizen Kane", 1941, "film", ["Drama", "Mystery"]),
            ("5", "MV-0005", "Double Indemnity", 1944, "film", ["Crime", "Drama"]),
            ("6", "MV-0006", "Gilda", 1946, "film", ["Drama", "Romance"]),
            ("7", "MV-0007", "Laura", 1944, "film", ["Mystery", "Drama"]),
            ("8", "MV-0008", "Out of the Past", 1947, "film", ["Crime", "Drama"]),
            ("9", "MV-0009", "Seven Samurai", 1954, "film", ["Action", "Drama"]),
            ("10", "MV-0010", "Some Like It Hot", 1959, "film", ["Comedy", "Romance"]),
            ("11", "MV-0011", "The Apartment", 1960, "film", ["Comedy", "Drama"]),
            ("12", "MV-0012", "The Maltese Falcon", 1941, "film", ["Crime", "Mystery"]),
            ("13", "MV-0013", "Tokyo Story", 1953, "film", ["Drama"]),
            ("14", "MV-0014", "Touch of Evil", 1958, "film", ["Crime", "Thriller"]),
            ("15", "MV-0015", "Vertigo", 1958, "film", ["Mystery", "Thriller"]),
            ("16", "SV-0001", "Columbo", 1971, "series", ["Crime", "Mystery"]),
            ("17", "SV-0002", "The Twilight Zone", 1959, "series", ["Sci-Fi", "Horror"]),
            ("18", "SV-0003", "Twin Peaks", 1990, "series", ["Crime", "Drama"]),
        ]
        let items: [[String: Any]] = titles.enumerated().map { index, t in
            ["id": "item-\(t.id)", "catalogID": t.catalog, "iTunesID": t.id, "title": t.title,
             "artworkURL": "", "type": t.type, "year": t.year, "genres": t.genres,
             "watched": index % 5 == 2, "dateAdded": 800_000_000.0 + Double(index) * 86_400]
        }
        let lists: [[String: Any]] = [
            ["id": "l1", "name": "Film Noir", "itemIDs": ["5", "6", "7", "8", "12", "14"]],
            ["id": "l2", "name": "Weekend Picks", "itemIDs": ["10", "11", "16"]],
            ["id": "l3", "name": "Rainy Sundays", "itemIDs": ["3", "13", "15", "18"]],
            ["id": "l4", "name": "Holiday Classics", "itemIDs": ["11"]],
            ["id": "l5", "name": "To Watch Next", "itemIDs": [String]()],
        ]
        return try! JSONSerialization.data(withJSONObject: ["items": items, "lists": lists])
    }()
}
