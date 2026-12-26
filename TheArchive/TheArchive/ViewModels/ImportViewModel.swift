import Foundation
import Combine

/// Brings a list of titles into the library.
@MainActor
final class ImportViewModel: ObservableObject {

    struct Progress: Equatable {
        var total = 0
        var done = 0
        var added = 0
        /// In the library already. Those are left as they are.
        var known = 0
        /// What the store has nothing for, or more than one thing.
        var missed: [String] = []

        var isFinished: Bool { done == total }
    }

    @Published private(set) var progress: Progress? = nil
    /// Why it stopped before the end, if it did.
    @Published private(set) var failure: SearchFailure? = nil

    private let library: LibraryViewModel
    private let watchlists: WatchlistViewModel
    private let services: TitleSearch
    private let pacer: RequestPacer
    private var waiting: [LibraryFile.Entry] = []
    private var isWanted = false
    private var task: Task<Void, Never>? = nil

    init(library: LibraryViewModel, watchlists: WatchlistViewModel, services: TitleSearch, pacer: RequestPacer) {
        self.library = library
        self.watchlists = watchlists
        self.services = services
        self.pacer = pacer
    }

    var isRunning: Bool { task != nil }

    /// Imports a file or a list. Titles that do not say whether they are owned
    /// or wanted are taken as `isWanted`. Returns how many it found in there.
    @discardableResult
    func start(_ text: String, isWanted: Bool) -> Int {
        let entries = LibraryFile.read(text)
        guard !entries.isEmpty, !isRunning else { return 0 }
        waiting = entries
        self.isWanted = isWanted
        progress = Progress(total: entries.count)
        resume()
        return entries.count
    }

    /// Goes on after a failure with what is left.
    func resume() {
        guard !isRunning, !waiting.isEmpty else { return }
        failure = nil
        task = Task {
            do { try await work() } catch { if !Task.isCancelled { failure = SearchFailure(error) } }
            task = nil
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        waiting = []
        progress = nil
        failure = nil
    }

    private func work() async throws {
        while !waiting.isEmpty {
            // Titles with an ID go forty at a time, the others one by one.
            var places = Array(waiting.indices.filter { waiting[$0].storeID != nil }.prefix(40))
            if places.isEmpty { places = [0] }
            var batch = places.map { waiting[$0] }
            if batch[0].storeID == nil { batch[0].storeID = try await find(batch[0]) }
            let ids = batch.compactMap(\.storeID)
            let isNew = { [library] (id: String) in library.item(iTunesID: id) == nil }
            var titles: [iTunesResult] = []
            let unknown = ids.filter(isNew)
            if !unknown.isEmpty {
                titles = try await ask(.apple) { try await self.services.lookUp(unknown) }
            }
            try Task.checkCancellation()
            let byID = Dictionary(titles.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for entry in batch { take(entry, byID) }
            for place in places.reversed() { waiting.remove(at: place) }
        }
    }

    private func take(_ entry: LibraryFile.Entry, _ titles: [String: iTunesResult]) {
        progress?.done += 1
        guard let id = entry.storeID else {
            progress?.missed.append(entry.label)
            return
        }
        if library.item(iTunesID: id) != nil {
            progress?.known += 1
        } else if let title = titles[id] {
            let item = library.add(title, isWanted: entry.isWanted ?? isWanted)
            library.update(item.id) { item in
                let isWanted = item.holding.isWanted
                item.holding = entry.holding
                item.holding.isWanted = isWanted
                item.watched = entry.watched
                if !entry.genres.isEmpty { item.genres = entry.genres }
            }
            progress?.added += 1
        } else {
            progress?.missed.append(entry.label)
            return
        }
        for name in entry.lists {
            if let list = watchlists.watchlists.first(where: { $0.name == name }) {
                watchlists.add(id, to: list.id)
            } else {
                watchlists.createList(named: name, holding: [id])
            }
        }
    }

    /// The one title in the store that an entry can only mean. A guess would
    /// put the wrong film in the library, with nothing to show for it.
    private func find(_ entry: LibraryFile.Entry) async throws -> String? {
        let season = SeasonTitle(entry.title, type: .series)
        let isSeason = season.season != nil
        let page = try await ask(.cheapCharts) {
            try await self.services.find(entry.title, isSeason ? .seasons : .movies, 0)
        }
        var matches = page.candidates.filter { candidate in
            guard isSeason else { return SearchRanking.match(candidate, entry.title) <= .exactWithoutArticle }
            let found = SeasonTitle(candidate.title, type: .series)
            return SearchRanking.match(candidate, season.show) <= .exactWithoutArticle && found.order == season.order
        }
        if let year = entry.year {
            // Countries differ on the year by one now and then.
            let near = matches.filter { $0.year.map { abs($0 - year) <= 1 } ?? true }
            matches = near.filter { $0.year == year }.isEmpty ? near : near.filter { $0.year == year }
        } else if Set(matches.compactMap(\.year)).count > 1 {
            return nil
        }
        return matches.first?.storeID
    }

    private func ask<Answer>(_ service: SearchPacer.Service, _ request: () async throws -> Answer) async throws -> Answer {
        try await pacer.waitForRoom(at: service, leaving: 4)
        do {
            return try await request()
        } catch where SearchFailure(error) == .unavailable {
            try await pacer.sleep(2)
            try await pacer.waitForRoom(at: service, leaving: 4)
            return try await request()
        }
    }
}
