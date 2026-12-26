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

    func test01_library() throws {
        try launch(sample)
        settle(12)
        snap("01-library")
        press(.down, times: 3)
        expect("Wanted", "the fourth row of the sidebar")
        snap("02-wanted")
        press(.right)
        snap("03-wanted-poster")
        press(.up)
        trace("up from the posters")
        press(.up)
        trace("up again")
        press(.select)
        settle(1)
        snap("04-filter-menu")
        press(.select)
        settle(1)
        snap("05-filter-submenu")
        press(.down)
        press(.select)
        settle(1)
        snap("06-filtered")
        press(.right)
        press(.select)
        settle(1)
        snap("07-sort-menu")
        press(.menu)
        settle(1)
        trace("sort menu closed")
    }

    func test02_title() throws {
        try launch(sample)
        settle(14)
        press(.right, times: 5)
        press(.select)
        settle(9)
        snap("10-title-owned")
        press(.up)
        trace("up from Open")
        snap("11-facts-line")
        press(.select)
        settle(5)
        snap("12-prices-owned")
        press(.menu)
        settle(1)
        trace("back from prices")
        press(.down, times: 2)
        press(.left)
        expect("trailer", "down to the links")
        snap("13-links")
        press(.select)
        settle(6)
        snap("13-trailer")
        press(.menu)
        settle(1)
        expect("trailer", "back from the trailer")
        press(.right, times: 1)
        press(.select)
        settle(10)
        snap("14-person")
        press(.right)
        press(.menu)
        settle(1)
        trace("back from the person")
        press(.up)
        press(.right, times: 2)
        trace("towards the panel")
        press(.up, until: "My Copy")
        press(.select)
        settle(2)
        snap("15-my-copy")
        press(.right, times: 3)
        press(.select)
        press(.down)
        trace("down to discs")
        press(.down)
        trace("down to paid")
        press(.down, times: 2)
        trace("down to notes")
        press(.down)
        expect("Done", "down to done")
        snap("16-my-copy-rated")
        press(.menu)
        settle(1)
        expect("My Copy", "back returns to My Copy")
        snap("17-title-rated")
        printStore("stars on Ghost")
    }

    func test03_wanted() throws {
        try launch(sample)
        settle(14)
        press(.down, times: 3)
        press(.right)
        press(.select)
        settle(6)
        snap("20-title-wanted")
        press(.up)
        press(.select)
        settle(5)
        snap("21-prices-wanted")
        press(.down)
        trace("on the targets")
        press(.right, times: 2)
        press(.select)
        settle(1)
        snap("22-target-chosen")
        press(.menu)
        settle(1)
        press(.right, until: "I Own It")
        press(.up, until: "I Own It")
        trace("the panel")
        press(.select)
        settle(1)
        snap("23-now-owned")
        press(.menu)
        settle(1)
        expectFocus("back on the Wanted shelf")
        snap("24-wanted-after")
        printStore("one wanted title owned")
    }

    func test04_discover() throws {
        try launch(sample)
        settle(40)
        press(.up, until: "Library")
        press(.right, times: 2)
        settle(3)
        snap("30-discover")
        press(.down)
        expectFocus("down from the tab")
        snap("31-discover-top")
        press(.right)
        press(.select)
        settle(1)
        snap("32-another")
        press(.right, times: 3)
        press(.up, until: "In Numbers")
        press(.select)
        settle(2)
        snap("33-numbers")
        press(.menu)
        settle(1)
        expect("In Numbers", "back from the numbers")
        press(.down)
        press(.select)
        settle(2)
        snap("33-wall")
        trace("the wall")
        settle(8)
        snap("33-wall-later")
        press(.menu)
        settle(1)
        expect("Poster Wall", "back from the wall")
        press(.left)
        trace("left of the column")
        press(.right)
        trace("back to the column")
        if focusedLabel != "nothing" { return }
        for n in 1...6 {
            press(.down)
            settle(1)
            snap("34-shelf-\(n)")
        }
        press(.up, until: "you own")
        press(.select)
        settle(9)
        expectFocus("a set has focus")
        snap("35-set")
        press(.up)
        trace("up in the set")
        if focusedLabel.contains("Want the") {
            press(.select)
            settle(1)
            snap("36-set-wanted")
        }
        press(.menu)
        settle(1)
        expectFocus("back from the set")
        printStore("missing ones wanted")
    }

    func test05_seasonsAndSearch() throws {
        try launch(sample)
        settle(14)
        press(.down, times: 2)
        press(.right)
        press(.select)
        settle(6)
        snap("40-season")
        press(.down)
        trace("links of a season")
        press(.select)
        settle(8)
        snap("41-all-seasons")
        press(.menu)
        press(.menu)
        settle(1)
        press(.up, until: "Library")
        press(.right)
        settle(1)
        press(.down)
        type("galaxy quest")
        settle(5)
        snap("42-search")
        press(.down)
        press(.select)
        settle(5)
        snap("43-search-title")
        press(.menu)
        settle(1)
        press(.up)
        erase(12)
        type("tim allen")
        settle(6)
        snap("44-search-actor")
        press(.down, times: 3)
        trace("down in the results")
        snap("45-search-actor-library")
    }

    func test06_phone() throws {
        try launch(sample)
        settle(4)
        press(.up, until: "Library")
        press(.right, times: 2)
        press(.down)
        press(.right, times: 4)
        press(.down, until: "Import")
        press(.select)
        settle(3)
        snap("50-phone")
        let address = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'http://'")).firstMatch
        print("TRACE address exists \(address.exists)")
        try address.label.write(to: shots.appendingPathComponent("url.txt"), atomically: true, encoding: .utf8)
        settle(25)
        snap("51-imported")
        printStore("imported titles")
        press(.menu)
        settle(1)
        expect("Import", "back from the import")
    }

    func test07_empty() throws {
        try launch(nil)
        press(.up, until: "Library")
        press(.right, times: 2)
        settle(1)
        press(.down)
        expectFocus("an empty Discover page")
        snap("60-discover-empty")
    }

    private var sample: Data {
        (try? Data(contentsOf: URL(fileURLWithPath: "/tmp/library.json"))) ?? Data()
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

    private func launch(_ library: Data?, _ arguments: String...) throws {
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
}
