import Foundation

/// Decides how long to wait before sending a search.
///
/// Search runs as you type, and both services behind it limit how often they
/// can be asked: CheapCharts allows 30 requests a minute and Apple's lookup
/// about 20. Every search uses one of each. Spelling out two or three titles on
/// a remote would pass that at one search per letter, so the pause after a
/// letter grows with use, and typing stops short of the limit to leave room for
/// what someone asks for outright.
nonisolated struct SearchPacer {

    /// The time the limits apply to.
    static let window: TimeInterval = 60
    /// Searches in any window.
    static let limit = 18
    /// The part of `limit` that typing may use. The rest is kept for the
    /// keyboard's Search key, Try Again and the next page of a row.
    static let typingLimit = 14

    private var sent: [Date] = []

    /// Notes a search as sent. Call it for a repeated search too.
    mutating func recordSearch(at now: Date) {
        sent = recent(at: now) + [now]
    }

    /// The wait before searching for text that may still be growing.
    func delayWhileTyping(_ text: String, at now: Date) -> TimeInterval {
        let used = recent(at: now).count
        // One letter matches half the store and is nearly always followed by
        // another, so it waits longest.
        let pause: TimeInterval = text.count < 2 ? 1.5 : (used < 8 ? 0.6 : 1.2)
        return max(pause, delayForRoom(within: Self.typingLimit, at: now))
    }

    /// The wait before a search someone asked for: none, unless the limit is
    /// reached.
    func delayWhenAsked(at now: Date) -> TimeInterval {
        delayForRoom(within: Self.limit, at: now)
    }

    /// How long until fewer than `limit` searches fall inside the window.
    private func delayForRoom(within limit: Int, at now: Date) -> TimeInterval {
        let recent = recent(at: now)
        guard recent.count >= limit else { return 0 }
        return recent[recent.count - limit].addingTimeInterval(Self.window).timeIntervalSince(now)
    }

    private func recent(at now: Date) -> [Date] {
        sent.filter { now.timeIntervalSince($0) < Self.window }
    }
}
