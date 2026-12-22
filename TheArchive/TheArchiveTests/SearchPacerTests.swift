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
        for service in SearchPacer.Service.allCases {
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
}
