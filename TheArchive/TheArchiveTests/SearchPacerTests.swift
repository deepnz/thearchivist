import XCTest
@testable import TheArchive

final class SearchPacerTests: XCTestCase {

    private let start = Date(timeIntervalSince1970: 0)

    /// A pacer that has sent one search a second.
    private func pacer(after count: Int) -> SearchPacer {
        var pacer = SearchPacer()
        for second in 0..<count { pacer.recordSearch(at: start.addingTimeInterval(Double(second))) }
        return pacer
    }

    func test_typing_waitsForAPause() {
        XCTAssertEqual(pacer(after: 0).delayWhileTyping("batman", at: start), 0.6)
    }

    func test_typing_waitsLongerForASingleLetter() {
        XCTAssertEqual(pacer(after: 0).delayWhileTyping("b", at: start), 1.5)
    }

    func test_typing_slowsDownWithUse() {
        XCTAssertEqual(pacer(after: 8).delayWhileTyping("batman", at: start.addingTimeInterval(8)), 1.2)
    }

    /// Typing stops short of the limit, so asking outright still works at once.
    func test_typing_leavesRoomForSearchesAskedFor() {
        let pacer = pacer(after: SearchPacer.typingLimit)
        let now = start.addingTimeInterval(20)
        XCTAssertEqual(pacer.delayWhileTyping("batman", at: now), 40, "until the first search is a minute old")
        XCTAssertEqual(pacer.delayWhenAsked(at: now), 0)
    }

    func test_asking_waitsAtTheLimit() {
        let pacer = pacer(after: SearchPacer.limit)
        XCTAssertEqual(pacer.delayWhenAsked(at: start.addingTimeInterval(20)), 40)
        XCTAssertEqual(pacer.delayWhenAsked(at: start.addingTimeInterval(60)), 0)
    }

    /// However fast the letters come, the services never see more than their
    /// limit in any minute.
    func test_neverPassesTheLimitInAnyMinute() {
        var pacer = SearchPacer()
        var now = start
        var sent: [Date] = []
        for i in 0..<200 {
            now += i.isMultiple(of: 5) ? pacer.delayWhenAsked(at: now)
                                       : pacer.delayWhileTyping("title", at: now)
            pacer.recordSearch(at: now)
            sent.append(now)
            now += 0.1
        }
        for first in sent {
            let inMinute = sent.filter { $0 >= first && $0 < first.addingTimeInterval(60) }.count
            XCTAssertLessThanOrEqual(inMinute, SearchPacer.limit)
        }
    }
}
