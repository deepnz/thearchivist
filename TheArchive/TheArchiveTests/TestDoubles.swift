import Foundation
@testable import TheArchive

/// A store that answers when told to, for testing what happens while a save is
/// on its way, and after one has failed.
@MainActor
final class FakeStore: LibraryStore {
    struct Offline: Error {}

    /// Makes every call fail, as they do without a connection.
    var isOffline = false
    /// Holds calls back until `release()`.
    var isHolding = false
    /// What another Apple TV changed in the meantime. A save brings it back.
    var changeItemElsewhere: (inout LibraryItem) -> Void = { _ in }
    var changeListElsewhere: (inout Watchlist) -> Void = { _ in }

    private(set) var savedItems: [LibraryItem] = []
    private(set) var deletedItemIDs: [String] = []
    private(set) var savedLists: [Watchlist] = []
    private(set) var deletedListIDs: [String] = []
    private var held: [CheckedContinuation<Void, Never>] = []

    func release() async {
        isHolding = false
        let waiting = held
        held = []
        waiting.forEach { $0.resume() }
        await settle()
    }

    private func answer() async throws {
        if isHolding { await withCheckedContinuation { held.append($0) } }
        if isOffline { throw Offline() }
    }

    func nextCatalogID(type: MediaType, above highest: Int) async -> String {
        isOffline ? CloudKitService.fallbackCatalogID(type: type)
                  : CloudKitService.formatCatalogID(type: type, count: highest + 1)
    }

    func saveItem(_ item: LibraryItem) async throws -> LibraryItem {
        try await answer()
        savedItems.append(item)
        var saved = item
        changeItemElsewhere(&saved)
        saved.ckRecord = saved.toCKRecord()
        return saved
    }

    func deleteItem(_ item: LibraryItem) async throws {
        try await answer()
        deletedItemIDs.append(item.iTunesID)
    }

    func saveWatchlist(_ list: Watchlist) async throws -> Watchlist {
        try await answer()
        savedLists.append(list)
        var saved = list
        changeListElsewhere(&saved)
        saved.ckRecord = saved.toCKRecord()
        return saved
    }

    func deleteWatchlist(_ list: Watchlist) async throws {
        try await answer()
        deletedListIDs.append(list.id)
    }
}

/// A clock that only moves when a test moves it.
@MainActor
final class TestClock {
    private(set) var now = Date(timeIntervalSince1970: 1_790_000_000) // September 2026
    private var sleepers: [Int: (wake: Date, continuation: CheckedContinuation<Void, Error>)] = [:]
    private var nextID = 0

    func sleep(_ seconds: TimeInterval) async throws {
        let id = nextID
        nextID += 1
        let wake = now.addingTimeInterval(seconds)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    sleepers[id] = (wake, continuation)
                }
            }
        } onCancel: {
            Task { @MainActor in
                self.sleepers.removeValue(forKey: id)?.continuation.resume(throwing: CancellationError())
            }
        }
    }

    /// Moves time on, and lets everything that was waiting for it run.
    func advance(by seconds: TimeInterval) async {
        await settle()
        now += seconds
        for (id, sleeper) in sleepers where sleeper.wake <= now {
            sleepers[id] = nil
            sleeper.continuation.resume()
        }
        await settle()
    }
}

/// Stands in for CheapCharts and iTunes Lookup.
@MainActor
final class FakeSearch {
    typealias Page = CheapChartsService.Page

    /// Answers a search. Throws to make it fail. Of a page for one kind of
    /// title, only that kind is passed on, as the service would.
    var answer: (_ query: String, _ kind: CheapChartsService.ItemType, _ offset: Int) throws -> Page
        = { _, _, _ in Page(candidates: [], more: []) }

    private(set) var searches: [String] = []
    private(set) var lookUps: [[String]] = []

    var services: TitleSearch {
        TitleSearch(
            find: { query, kind, offset in
                self.searches.append(kind == .all ? query : "\(query) \(kind.rawValue)+\(offset)")
                let page = try self.answer(query, kind, offset)
                guard kind != .all else { return page }
                return Page(candidates: page.candidates.filter { .init($0.type) == kind },
                            more: page.more.filter { .init($0) == kind })
            },
            lookUp: { ids in
                self.lookUps.append(ids)
                return ids.compactMap { self.known[$0] }
            }
        )
    }

    /// The titles a page is made of. Candidates are looked up by ID later, so
    /// they are remembered here.
    func page(_ titles: [(id: String, title: String, type: MediaType)], more: Set<MediaType> = []) -> Page {
        for title in titles {
            known[title.id] = .sample(id: title.id, title: title.title, type: title.type)
        }
        return Page(candidates: titles.map {
            .init(storeID: $0.id, title: $0.title, year: 1990, type: $0.type)
        }, more: more)
    }

    private var known: [String: iTunesResult] = [:]
}

extension iTunesResult {
    static func sample(id: String = "1", title: String = "Laura", year: Int = 1944,
                       type: MediaType = .film, genre: String? = nil) -> iTunesResult {
        iTunesResult(id: id, title: title, year: year, type: type, artworkURL: "", genre: genre)
    }
}

/// Lets tasks already under way run as far as they can.
@MainActor
func settle() async {
    for _ in 0..<40 { await Task.yield() }
}
