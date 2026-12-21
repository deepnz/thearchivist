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
    }

    // MARK: - Walks

    func test1_landing() throws {
        try launch(seeded: true)
        snap("01-landing")
        press(.down)
        press(.right, times: 4)
        snap("02-genre")
        press(.down)
        press(.right, times: 3)
        snap("03-grid")
        press(.up)
        press(.up)
        press(.up)
        snap("04-tab-bar")
        press(.down)
        press(.left)
        press(.down)
        snap("05-sidebar-list")
        press(.right)
        press(.down)
        press(.down)
        press(.right)
        press(.left)
        press(.left)
        snap("06-back-in-sidebar")
    }

    func test2_watchlist() throws {
        try launch(seeded: true, "-uiPreviewTab", "1")
        snap("07-watchlist")
        press(.right, times: 3)
        press(.select)
        snap("08-add-titles")
        press(.down)
        press(.right)
        press(.select)
        press(.up)
        press(.select)
        snap("09-title-added")
        press(.down)
        press(.down)
        press(.down)
        press(.right, times: 2)
        press(.left, times: 3)
        snap("10-left-from-second-row")
    }

    func test3_detail() throws {
        try launch(seeded: true)
        press(.down)
        press(.down)
        press(.right, times: 2)
        press(.select)
        snap("11-detail")
        press(.menu)
        snap("12-back-from-detail")
    }

    func test4_lists() throws {
        try launch(seeded: true)
        press(.left)
        press(.down, times: 5)
        snap("13-empty-list")
        press(.right)
        press(.left)
        press(.down)
        snap("14-new-list-row")
        press(.select)
        snap("15-new-list-alert")
        press(.menu)
        press(.up, times: 7)
        press(.right)
        snap("16-search-tab")
    }

    func test5_empty() throws {
        try launch(seeded: false)
        snap("17-empty-library")
        press(.down)
        press(.down)
        press(.select)
        snap("18-search-from-empty")
    }

    // MARK: - Remote

    private func press(_ button: XCUIRemote.Button, times: Int = 1) {
        for _ in 0..<times {
            XCUIRemote.shared.press(button)
            Thread.sleep(forTimeInterval: 0.7)
        }
        let names: [XCUIRemote.Button: String] = [.up: "up", .down: "down", .left: "left", .right: "right",
                                                  .select: "select", .menu: "menu"]
        trace("\(names[button] ?? "?") x\(times)")
    }

    private func trace(_ step: String) {
        let focus = app.descendants(matching: .any)
            .matching(NSPredicate(format: "hasFocus == true")).firstMatch
        let focused = focus.exists
            ? "'\(focus.label)' (\(focus.elementType.rawValue)) at \(Int(focus.frame.midX)),\(Int(focus.frame.midY))"
            : "nothing"
        let selected = app.buttons.matching(NSPredicate(format: "selected == true"))
            .allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        let score = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ films?, [0-9]+ series")).firstMatch
        print("TRACE \(name) \(step) -> focus \(focused); selected [\(selected)]; score \(score.exists ? score.label : "none")")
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
