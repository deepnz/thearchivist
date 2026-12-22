import Foundation

/// Decides how long to wait before asking the services behind search.
///
/// Search runs as you type, and both services limit how often they can be
/// asked. Spelling out two or three titles on a remote would pass that at one
/// search per letter, so the pause after a letter grows with use, and typing
/// stops short of the limits to leave room for what someone asks for outright.
nonisolated struct SearchPacer {

    enum Service: CaseIterable {
        /// Finds titles. It allows 30 requests a minute.
        case cheapCharts
        /// Looks them up. It allows about 20 a minute.
        case apple

        /// The most requests to send in any window.
        var limit: Int {
            switch self {
            case .cheapCharts: return 28
            case .apple:       return 18
            }
        }
    }

    /// The time the limits apply to.
    static let window: TimeInterval = 60
    /// The part of each limit that typing leaves for the keyboard's Search key,
    /// Try Again and the next page of a row.
    static let reserve = 4

    private var sent: [Service: [Date]] = [:]

    /// Notes a request as sent. Call it for a repeated one too.
    mutating func record(_ service: Service, at now: Date) {
        sent[service] = recent(service, at: now) + [now]
    }

    /// The wait before a request: none, unless the limit is reached. With
    /// `reserve`, it is reached that many requests sooner.
    func delay(before service: Service, at now: Date, leaving reserve: Int = 0) -> TimeInterval {
        let recent = recent(service, at: now)
        let limit = service.limit - reserve
        guard recent.count >= limit else { return 0 }
        return recent[recent.count - limit].addingTimeInterval(Self.window).timeIntervalSince(now)
    }

    /// The wait before searching for text that may still be growing.
    func delayWhileTyping(_ text: String, at now: Date) -> TimeInterval {
        // One letter, or an article, matches half the store and is nearly always
        // followed by more, so it waits longest.
        let isBarelyStarted = text.count < 2 || ["an", "the"].contains(text.lowercased())
        let isBusy = Service.allCases.contains { recent($0, at: now).count >= $0.limit / 2 }
        let pause: TimeInterval = isBarelyStarted ? 1.5 : (isBusy ? 1.2 : 0.6)
        return Service.allCases.map { delay(before: $0, at: now, leaving: Self.reserve) }.reduce(pause, max)
    }

    private func recent(_ service: Service, at now: Date) -> [Date] {
        (sent[service] ?? []).filter { now.timeIntervalSince($0) < Self.window }
    }
}
