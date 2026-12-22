import XCTest
@testable import TheArchive

final class SearchPacerTests: XCTestCase {

    private let start = Date(timeIntervalSince1970: 0)

    /// A pacer that has sent a service one request a second.
    private func pacer(after count: Int, to service: SearchPacer.Service = .apple) -> SearchPacer {
        var pacer = SearchPacer()
        for second in 0..<count { pacer.record(service, at: start.addingTimeInterval(Double(second))) }
        return pacer
    }

    func test_typing_waitsForAPause() {
        XCTAssertEqual(SearchPacer().delayWhileTyping("batman", at: start), 0.6)
    }

    func test_typing_waitsLongerAtTheStartOfATitle() {
        for text in ["b", "The", "an"] {
            XCTAssertEqual(SearchPacer().delayWhileTyping(text, at: start), 1.5)
        }
        XCTAssertEqual(SearchPacer().delayWhileTyping("the b", at: start), 0.6)
    }

    func test_typing_slowsDownWithUse() {
        for service in SearchPacer.Service.allCases {
            let used = pacer(after: service.limit / 2, to: service)
            XCTAssertEqual(used.delayWhileTyping("batman", at: start.addingTimeInterval(20)), 1.2)
        }
    }

    /// Typing stops short of either limit, so asking outright still works at
    /// once.
    func test_typing_leavesRoomForSearchesAskedFor() {
        for service in SearchPacer.Service.allCases {
            let used = pacer(after: service.limit - SearchPacer.reserve, to: service)
            let now = start.addingTimeInterval(30)
            XCTAssertEqual(used.delayWhileTyping("batman", at: now), 30, "until the first request is a minute old")
            XCTAssertEqual(used.delay(before: service, at: now), 0)
        }
    }

    func test_limits_applyToEachServiceByItself() {
        let used = pacer(after: SearchPacer.Service.apple.limit)
        XCTAssertEqual(used.delay(before: .apple, at: start.addingTimeInterval(20)), 40)
        XCTAssertEqual(used.delay(before: .cheapCharts, at: start.addingTimeInterval(20)), 0)
        XCTAssertEqual(used.delay(before: .apple, at: start.addingTimeInterval(60)), 0)
    }
}
