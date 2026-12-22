import Foundation

/// Decides how long to wait before asking the services behind search, which
/// both limit how often they can be asked.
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
    ///
    /// It grows from 0.6 seconds to 4 as either limit is used up. Results keep
    /// up with the first letters of a title, and near the limit only the text
    /// someone stops at is searched for. If the pause stayed short, typing at two
    /// seconds a letter would reach the limit during the second title, and its
    /// results would come 20 seconds late.
    func delayWhileTyping(_ text: String, at now: Date) -> TimeInterval {
        let used = Service.allCases.map { Double(recent($0, at: now).count) / Double($0.limit) }.max() ?? 0
        let pause = 0.6 + 3.4 * used * used * used
        // One letter, or an article, matches half the store and is nearly always
        // followed by more.
        let isBarelyStarted = text.count < 2 || ["an", "the"].contains(text.lowercased())
        return isBarelyStarted ? max(pause, 1.5) : pause
    }

    private func recent(_ service: Service, at now: Date) -> [Date] {
        (sent[service] ?? []).filter { now.timeIntervalSince($0) < Self.window }
    }
}
