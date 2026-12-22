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
        let top = openButtonTop
        press(.down)
        expect("Film Noir", "down reaches the first watchlist")
        press(.select)
        snap("21-on-a-list")
        expectOpenButton(at: top)
        press(.down, times: 2)
        press(.select)
        snap("22-on-two-lists")
        printStore("one title, on two lists")
        press(.up, times: 3)
        expect("In Your Library", "up returns to the library button")
        press(.menu)
        settle(1)
        expect(card, "back returns to the same result")
        snap("23-back-in-results")

        press(.right)
        press(.select)
        let longTop = openButtonTop
        press(.select)
        expect("In Your Library", "a press adds it, and focus stays")
        snap("24-added")
        expectOpenButton(at: longTop)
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

        // Taken out again, from the same page.
        press(.select)
        settle(1)
        press(.up, until: "In Your Library")
        press(.select)
        settle(1)
        choose("Remove")
        settle(1)
        expect("Add to Library", "a removed title can be added again")
        snap("28-removed")
        printStore("one title of the two, and an empty Gotham Nights")
        press(.left)
        expect("Open in Apple TV", "left of the panel is Open in Apple TV")
        press(.right)
        expect("Mark Watched", "right of it is Mark Watched")
        snap("281-mark-watched")
        press(.right)
        expect("Add to Library", "right returns to the panel")
        press(.menu)
        settle(1)
        press(.menu)
        expect("Search Apple TV", "back from the results is the tab bar")
        press(.menu)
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
            settle(8)
            snap("4\(i + 2)-\(query)")
            press(.down)
            expect(query == "zz" ? "Keyboard" : "Try Again", "down from the letters, on \(query)")
            if query != "zz" { press(.up) }
            expect("Keyboard", "back on the letters")
            erase(query.count)
        }
        type("batman")
        settle(3)
        snap("46-search-recovered")
    }

    /// From an empty list, to Search, to a title on that list, and back.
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
        settle(2)
        expect("Search Apple TV", "Search opens on its tab")
        snap("53-search-for-a-list")
        press(.menu)
        settle(2)
        expect("Add Titles", "back from the tab returns to the empty list")
        snap("531-back-from-the-tab")
        searchFromAddTitles()
        press(.down)
        expect("Keyboard", "down from the tab is the letters")
        press(.menu)
        settle(2)
        expect("Add Titles", "back from the letters returns there too")
        searchFromAddTitles()
        press(.down)
        type("batman")
        settle(3)
        snap("54-results-for-a-list")
        press(.down)
        press(.right)
        press(.select)
        settle(1)
        expect("To Watch Next", "the page starts on the list someone came from")
        press(.select)
        snap("55-title-on-the-list")
        press(.menu)
        settle(1)
        expect("The Batman", "back returns to the result")
        press(.menu)
        settle(2)
        expect("The Batman", "back again returns to the list, on the title just found")
        snap("56-back-on-the-list")
        press(.left)
        expect("To Watch Next", "left is the list in the sidebar")
        printStore("To Watch Next has one title")
        press(.up, until: "Library")
        press(.right)
        settle(1)
        snap("57-search-without-a-list")
        press(.down, times: 2)
        press(.menu)
        expect("Search Apple TV", "without a list to go to, back is the tab bar")
    }

    /// From a list's Add Titles button to its Search button, and on to Search.
    private func searchFromAddTitles() {
        press(.select)
        settle(1)
        press(.up, until: "Done")
        press(.left)
        press(.select)
        settle(2)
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
        settle(1.5)
        expect("Add Titles", "Done returns to the button it opened from")
        press(.down, times: 2)
        trace("down into the list, which started with \(first)")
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
        settle(1.5)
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
        expect("12 Angry Men", "right from All Titles is the first poster")
        press(.right)
        let opened = focusedName
        press(.select)
        settle(1)
        expect("Open in Apple TV", "a title in the library starts on Open in Apple TV")
        settle(1)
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
        press(.down, times: 4)
        press(.right, until: "Add genre")
        expect("Add genre", "the last of the genres is Add Genre")
        snap("84-last-genres")
        press(.select)
        settle(1)
        snap("85-name-a-genre")
        type("Neorealism\n")
        settle(1.5)
        expect("Add genre", "naming a genre returns to Add Genre")
        snap("86-new-genre")
        press(.up, times: 6)
        press(.right, until: "Film Noir")
        expect("Film Noir", "right of the buttons is the first list")
        press(.select)
        snap("87-on-a-list")
        printStore("\(opened) is watched, tagged and on Film Noir")
        press(.menu)
        settle(1.5)
        expect(opened, "back returns to the poster")

        press(.select)
        settle(1)
        press(.right, times: 2)
        press(.up)
        expect("In Your Library", "up from the lists is the library button")
        press(.select)
        settle(1)
        snap("88-remove-asks")
        press(.menu)
        settle(1)
        expect("In Your Library", "cancelling returns to the button")
        press(.select)
        settle(1)
        choose("Remove")
        settle(2)
        expect("Casablanca", "removing \(opened) goes on to the next title")
        snap("89-after-removing")
        printStore("17 titles, and Film Noir back to six")
    }

    /// Taking a title off the list that is open.
    func test09_takeOffTheOpenList() throws {
        try launch()
        press(.left, until: "Film Noir", then: .down)
        press(.right)
        press(.right)
        expect("Gilda", "the second title")
        press(.select)
        settle(1)
        press(.right, times: 2)
        expect("Film Noir", "right of the buttons is the first list")
        press(.select)
        snap("91-taken-off")
        press(.menu)
        settle(1.5)
        expect("Laura", "back goes on to the title that took its place")
        snap("92-next-title")
        press(.left, times: 2)
        expect("Film Noir", "left is still the open list")

        // The last one on a list leaves its Add Titles button.
        press(.down, until: "Holiday Classics")
        press(.right)
        press(.select)
        settle(1)
        press(.right, until: "Holiday Classics")
        press(.right)
        press(.down, until: "Holiday Classics")
        press(.select)
        press(.menu)
        settle(1.5)
        expect("Add Titles", "back from the last title is Add Titles")
        snap("93-emptied")
    }

    /// A great many titles: scrolling, and the way back up.
    func test10_longLibrary() throws {
        try launch(Self.library(of: 1500))
        press(.right)
        expect("A Title 001", "right from All Titles is the first poster")
        press(.down, times: 14)
        snap("101-deep")
        let deep = focusedName
        press(.menu)
        settle(1)
        expect("A Title 001", "back goes to the top of the grid first, from \(deep)")
        snap("102-top")
        press(.menu)
        settle(1)
        expect("Library", "back again is the tab bar")
        press(.down)
        expect("A Title 001", "down from the tab bar is the poster it left")
        press(.down, times: 6)
        let left = focusedName
        press(.left)
        expect("All Titles", "left is the open section")
        press(.right)
        expect(left, "right returns to the poster it left")
        snap("103-from-the-sidebar")
        press(.up, times: 7)
        trace("up past the first row")
        press(.right, times: 2)
        trace("a genre")
        snap("104-genre")
        press(.down)
        trace("down into the genre")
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
        expect("Rename Friday Night", "focus is still on Rename")
        snap("112-renamed")
        press(.right)
        press(.select)
        settle(1)
        snap("113-delete-asks")
        choose("Delete")
        settle(1.5)
        expect("All Titles", "deleting a list goes to All Titles")
        let isSelected = app.buttons.matching(NSPredicate(format: "label == 'All Titles' AND selected == true")).firstMatch.exists
        print("TRACE \(isSelected ? "OK  " : "FAIL") the grid shows All Titles")
        XCTAssertTrue(isSelected, "the grid shows another section")
        snap("114-deleted")
        printStore("four lists")
    }

    /// Every way round the Library page.
    func test12_libraryPage() throws {
        try launch()
        expect("All Titles", "the app opens on All Titles")
        snap("121-landing")
        press(.right)
        expect("12 Angry Men", "right from All Titles is the first poster")
        press(.up)
        expect("All Genres", "up from the posters is the chosen genre")
        press(.right, times: 2)
        trace("two genres along")
        snap("122-genre-chosen")
        press(.down)
        trace("down into the filtered grid")
        press(.up)
        press(.left, times: 2)
        expect("All Genres", "left again to All Genres")
        press(.up)
        trace("up from the genres")
        press(.select)
        settle(1)
        snap("123-sort")
        press(.down, times: 2)
        press(.select)
        settle(1)
        trace("sorted by year")
        snap("124-newest-first")
        press(.select)
        settle(1)
        snap("125-sort-again")
        press(.menu)
        settle(1)
        press(.up)
        expect("Library", "up from Sort is the tab bar")
        press(.down)
        trace("down from the tab bar")
        press(.left)
        expect("All Titles", "left is the open section")
        press(.down)
        snap("126-films")
        press(.down)
        snap("127-tv-shows")
        press(.down)
        press(.right)
        trace("right from the first list")
        press(.up)
        press(.up)
        expect("Add Titles", "up into a list's buttons is Add Titles")
        snap("128-list-buttons")
    }

    /// A library with nothing in it.
    func test13_emptyLibrary() throws {
        try launch(nil)
        expect("Search Apple TV", "an empty library starts on its Search button")
        snap("131-empty")
        press(.select)
        settle(2)
        expect("Search Apple TV", "Search opens on its tab")
        snap("132-search")
        press(.down)
        expect("Keyboard", "down from the tab is the letters")
        type("batman")
        settle(3)
        press(.down)
        press(.select)
        settle(1)
        snap("133-no-lists")
        press(.select)
        press(.menu)
        settle(1)
        press(.menu)
        press(.left)
        settle(1)
        trace("the Library tab")
        press(.down)
        expect("Batman", "down from the tab bar is the new title")
        snap("134-one-title")
        printStore("one title")
    }

    /// The real search services, for how it looks with real artwork.
    func test14_live() throws {
        try launch(Self.sample, "-live")
        openSearchTab()
        press(.down)
        type("star wars")
        waitForResult("Star Wars")
        snap("141-live-star-wars")
        press(.down)
        snap("142-live-results")
        press(.select)
        settle(3)
        snap("143-live-title")
        let top = openButtonTop
        press(.down)
        press(.select)
        snap("144-live-listed")
        expectOpenButton(at: top)
        press(.menu)
        settle(1)
        snap("1441-live-back")
        press(.down)
        snap("1442-live-shows")
        press(.select)
        settle(3)
        snap("145-live-show")
        press(.menu)
        settle(1)
        press(.up, until: "Keyboard")
        erase(9)
        // The start of a great many titles, and slow for the service.
        type("the")
        settle(6)
        snap("147-live-the")
        type(" office")
        waitForResult("The Office")
        snap("146-live-the-office")
        erase(10)
        type("lord of the rings")
        waitForResult("Lord of the Rings")
        snap("148-live-lord-of-the-rings")
    }

    private var openButtonTop: CGFloat { app.buttons["Open in Apple TV"].frame.minY }

    /// Adding a title must not move the page under it.
    private func expectOpenButton(at top: CGFloat) {
        let now = openButtonTop
        print("TRACE \(abs(now - top) < 1 ? "OK  " : "FAIL") the page stays still: the button was at \(top) and is at \(now)")
        XCTAssertEqual(now, top, accuracy: 1, "adding moved the page")
    }

    /// Waits until the title is among the results, and logs how long that took.
    private func waitForResult(_ title: String) {
        let start = Date()
        let card = app.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] %@ AND (label BEGINSWITH 'Film:' OR label BEGINSWITH 'TV show:')", title)).firstMatch
        let isThere = card.waitForExistence(timeout: 25)
        let seconds = String(format: "%.1f", Date().timeIntervalSince(start))
        print("TRACE \(isThere ? "OK  " : "FAIL") results for \(title) after \(seconds) s")
        if !isThere {
            print("TRACE page says \(app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label))")
            snap("fail-\(title.replacingOccurrences(of: " ", with: "-"))")
        }
        XCTAssertTrue(isThere, "no results for \(title)")
        // For the posters.
        settle(3)
    }

    /// A library filled through Search, on the real services: how every page
    /// looks once its titles have artwork.
    func test15_liveLibrary() throws {
        try launch(nil, "-live")
        press(.select)
        settle(2)
        press(.down)
        for (i, query) in ["casablanca", "jurassic park", "the office", "planet earth"].enumerated() {
            type(query)
            waitForResult(query)
            press(.down)
            for n in 0..<4 {
                press(.select)
                settle(2)
                if i == 0, n == 0 {
                    snap("151-live-first")
                    // Straight onto a new list, which adds it to the library.
                    press(.down)
                    expect("New List", "without lists, down is New List")
                    press(.select)
                    settle(1)
                    type("Movie Night\n")
                    settle(1.5)
                    snap("152-live-new-list")
                } else if n % 2 == 0 {
                    press(.down)
                    press(.select)
                } else {
                    press(.select)
                }
                if i == 1, n == 2 { snap("153-live-listed") }
                press(.menu)
                settle(1)
                if n < 3 { press(.right) }
            }
            snap("154-live-\(query.replacingOccurrences(of: " ", with: "-"))")
            press(.up, until: "Keyboard")
            erase(query.count)
        }
        printStore("up to 16 titles, about half of them on Movie Night")
        press(.up)
        press(.left)
        settle(2)
        press(.down)
        settle(3)
        snap("155-live-library")
        press(.select)
        settle(2)
        snap("156-live-from-library")
        press(.right, until: "Movie Night")
        snap("157-live-panel")
        press(.menu)
        settle(1.5)
        press(.left, until: "All Titles")
        press(.down, until: "Movie Night")
        settle(3)
        snap("158-live-list")
        press(.right)
        press(.up, until: "Add Titles")
        press(.select)
        settle(3)
        press(.right)
        snap("159-live-add-titles")
    }

    /// Presses the button of an alert, whichever way its buttons lie.
    private func choose(_ button: String) {
        for direction in [XCUIRemote.Button.right, .left, .left, .down, .up] where focusedLabel != button {
            press(direction)
        }
        expect(button, "the alert has \(button)")
        press(.select)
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
