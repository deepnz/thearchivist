import XCTest
@testable import TheArchive

final class SearchPacerTests: XCTestCase {

    private let start = Date(timeIntervalSince1970: 0)

    /// A pacer that has sent a service one request a second.
    private func pacer(after count: Int, to service: SearchPacer.Service) -> SearchPacer {
        var pacer = SearchPacer()
        for second in 0..<count { pacer.record(service, at: start.addingTimeInterval(Double(second))) }
        return pacer
    }

    func test_typing_waitsLongerAsALimitComesNear() {
        XCTAssertEqual(SearchPacer().delayWhileTyping("batman", at: start), 0.6)
        for service in SearchPacer.Service.behindSearch {
            let waits = (0...service.limit).map {
                pacer(after: $0, to: service).delayWhileTyping("batman", at: start.addingTimeInterval(30))
            }
            XCTAssertEqual(waits, waits.sorted())
            XCTAssertLessThan(waits[service.limit / 2], 1.1)
            XCTAssertEqual(waits.last!, 4, accuracy: 0.001)
        }
    }

    func test_typing_waitsLongerAtTheStartOfATitle() {
        for text in ["b", "The", "an"] {
            XCTAssertEqual(SearchPacer().delayWhileTyping(text, at: start), 1.5)
        }
        XCTAssertEqual(SearchPacer().delayWhileTyping("the b", at: start), 0.6)
    }

    func test_limit_isReachedByEachServiceByItself() {
        let used = pacer(after: SearchPacer.Service.apple.limit, to: .apple)
        XCTAssertEqual(used.delay(before: .apple, at: start.addingTimeInterval(20)), 40)
        XCTAssertEqual(used.delay(before: .cheapCharts, at: start.addingTimeInterval(20)), 0)
        XCTAssertEqual(used.delay(before: .apple, at: start.addingTimeInterval(60)), 0)
    }

    func test_reserve_isLeftForOthers() {
        let used = pacer(after: SearchPacer.Service.apple.limit - 4, to: .apple)
        XCTAssertEqual(used.delay(before: .apple, at: start.addingTimeInterval(20)), 0)
        XCTAssertEqual(used.delay(before: .apple, at: start.addingTimeInterval(20), leaving: 4), 40)
    }

    @MainActor
    func test_background_standsBackForSearches() async throws {
        let clock = TestClock()
        let pacer = RequestPacer(now: { clock.now }, sleep: { try await clock.sleep($0) })
        try await pacer.waitForRoom(at: .cheapCharts)

        var isSent = false
        let task = Task {
            try await pacer.waitInBackground(for: .cheapCharts)
            isSent = true
        }
        await clock.advance(by: 10)
        XCTAssertFalse(isSent, "someone has just searched")
        await clock.advance(by: 6)
        XCTAssertTrue(isSent)
        try await task.value
    }

    @MainActor
    func test_background_leavesMostOfTheLimit() async {
        let clock = TestClock()
        let pacer = RequestPacer(now: { clock.now }, sleep: { try await clock.sleep($0) })
        var sent = 0
        let task = Task {
            while !Task.isCancelled {
                try await pacer.waitInBackground(for: .cheapCharts)
                sent += 1
            }
        }
        await clock.advance(by: 50)
        XCTAssertEqual(sent, 12, "of the 28 that the service allows")
        task.cancel()
    }
}
