import UIKit
import XCTest

/// Temporary: walks the app with the remote on sample data, logging where focus
/// lands after each press and saving screenshots. Run by tvos-preview.yml.
@MainActor
final class LayoutPassTests: XCTestCase {

    private let bundleID = "deepak-nalla.TheArchive"
    private let shots = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SHOT_DIR"] ?? "/tmp/shots")
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
        // Kept for the workflow, which seeds the version on master with it.
        try? Self.sample.write(to: shots.appendingPathComponent("sample.json"))
    }

    // MARK: - Walks

    func test1_landing() throws {
        try launch(seeded: true)
        snap("01-landing")
        press(.right)
        press(.right, times: 2)
        press(.up)
        press(.right, times: 4)
        press(.down)
        press(.right, times: 2)
        snap("02-drama")
        press(.up)
        press(.up)
        press(.up)
        press(.down)
        press(.left, times: 5)
        snap("03-back-in-sidebar")
        press(.down)
        press(.right)
        press(.left)
        press(.down)
        press(.down)
        press(.right)
        press(.down)
        snap("04-film-noir")
        press(.left, times: 2)
        press(.up, times: 3)
    }

    func test2_sort() throws {
        try launch(seeded: true)
        press(.right)
        press(.up)
        press(.up)
        press(.select)
        snap("05-sort-menu")
        press(.down)
        press(.select)
        snap("06-sorted")
    }

    func test3_addTitles() throws {
        try launch(seeded: true)
        press(.down, times: 3)
        press(.right)
        press(.up)
        press(.up)
        snap("07-list-buttons")
        press(.select)
        if focusedLabel == "Done" { press(.down) }
        snap("08-add-titles")
        press(.select)
        press(.select)
        press(.up)
        press(.select)
        snap("09-titles-added")
        press(.left, times: 3)
    }

    func test4_detail() throws {
        try launch(seeded: true)
        press(.right)
        press(.right, times: 3)
        press(.select)
        snap("10-detail")
        press(.right)
        press(.select)
        press(.menu)
        snap("11-back-from-detail")
        press(.select)
        chipAndField()
    }

    /// Run on master only, for the detail sheet as it was.
    func test8_beforeDetail() throws {
        try launch(seeded: true, "-uiPreviewTab", "0")
        press(.down, until: "Film: ")
        press(.right, until: "Citizen Kane")
        press(.select)
        snap("10-detail")
        chipAndField()
    }

    private func chipAndField() {
        press(.down)
        press(.right, until: "Drama")
        snap("20-genre-chip")
        press(.down, until: "Custom genre")
        snap("21-genre-field")
    }

    func test5_lists() throws {
        try launch(seeded: true)
        press(.down, times: 7)
        snap("12-empty-list")
        press(.right)
        press(.left)
        press(.down)
        press(.select)
        snap("13-new-list-alert")
        press(.menu)
        // Deleting a list must leave focus somewhere, and not on a row that
        // selects another list by accident.
        press(.up)
        press(.up)
        press(.right)
        press(.up)
        press(.up)
        press(.right, times: 2)
        press(.select)
        snap("17-delete-alert")
        for _ in 0..<3 where focusedLabel != "Delete" { press(.right) }
        press(.select)
        snap("18-list-deleted")
        press(.down)
    }

    func test6_tabs() throws {
        try launch(seeded: true)
        press(.up)
        press(.right)
        snap("14-search")
        press(.down)
        snap("22-search-field")
        press(.up)
        press(.left)
        snap("19-back-on-library-tab")
        press(.down)
        press(.left)
        press(.home)
        app.activate()
        Thread.sleep(forTimeInterval: 2)
        trace("back from home")
    }

    func test7_empty() throws {
        try launch(seeded: false)
        snap("15-empty-library")
        press(.right)
        press(.select)
        snap("16-search-from-empty")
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
        for _ in 0..<10 where !focusedLabel.contains(text) { press(button) }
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
            .matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ films?, [0-9]+ series")).firstMatch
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

    private func launch(seeded: Bool, _ arguments: String...) throws {
        app = XCUIApplication()
        app.launch()
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        try seed(seeded ? Self.sample : nil)

        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        Thread.sleep(forTimeInterval: 4)
        trace("launch \(arguments.joined(separator: " "))")
    }

    /// Writes the simulator's local store, or removes it for an empty library.
    private func seed(_ json: Data?) throws {
        let apps = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        for dir in try FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil) {
            let meta = dir.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard NSDictionary(contentsOf: meta)?["MCMMetadataIdentifier"] as? String == bundleID else { continue }
            let documents = dir.appendingPathComponent("Documents")
            try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
            let file = documents.appendingPathComponent("sim-dev-store.json")
            if let json {
                try json.write(to: file)
            } else {
                try? FileManager.default.removeItem(at: file)
            }
            print("TRACE seeded \(json?.count ?? 0) bytes")
            return
        }
        XCTFail("No container for \(bundleID) under \(apps.path)")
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
