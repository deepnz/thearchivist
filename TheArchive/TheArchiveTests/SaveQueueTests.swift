import XCTest
@testable import TheArchive

@MainActor
final class SaveQueueTests: XCTestCase {

    private struct Failure: Error {}

    /// Edits made during a save are folded into one more save, and never run
    /// beside it.
    func test_changesToOneRecord_runOneAtATime() async {
        let queue = SaveQueue()
        var log: [String] = []
        var release: CheckedContinuation<Void, Never>?
        queue.send("a") {
            log.append("first starts")
            await withCheckedContinuation { release = $0 }
            log.append("first ends")
        }
        await settle()
        queue.send("a") { log.append("second") }
        queue.send("a") { log.append("third") }
        queue.send("b") { log.append("other record") }
        await settle()
        XCTAssertEqual(log, ["first starts", "other record"])
        XCTAssertTrue(queue.isRunning("a"))

        release?.resume()
        await settle()
        XCTAssertEqual(log, ["first starts", "other record", "first ends", "third"])
        XCTAssertFalse(queue.isRunning("a"))
    }

    func test_failedChange_isKeptAndSentAgain() async {
        let queue = SaveQueue()
        var reported: [Set<String>] = []
        queue.onFailuresChanged = { reported.append($0) }
        var isOffline = true
        var saves = 0
        queue.send("a") {
            if isOffline { throw Failure() }
            saves += 1
        }
        await settle()
        XCTAssertEqual(reported, [["a"]])

        queue.retryFailed()
        await settle()
        XCTAssertEqual(reported, [["a"]], "still not saved")

        isOffline = false
        queue.retryFailed()
        await settle()
        XCTAssertEqual(saves, 1)
        XCTAssertEqual(reported, [["a"], []])
    }
}
