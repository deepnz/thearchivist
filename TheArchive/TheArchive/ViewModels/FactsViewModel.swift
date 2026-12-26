import Foundation
import Combine

/// Collects what the services know about the titles in the library: prices, 4K,
/// people and sets.
///
/// It works through the library in the background, a few titles at a time, and
/// leaves most of what the services allow to Search. A library of 500 titles
/// takes about ten minutes the first time. Everything is kept on the device, and
/// asked for again only when it is likely to have changed.
@MainActor
final class FactsViewModel: ObservableObject {

    /// What is known about each title, by its iTunes ID.
    @Published private(set) var facts: [String: TitleFacts] = [:]
    /// The series, shows, people and awards looked up so far.
    @Published private(set) var sets: [String: CollectionSet] = [:] {
        didSet { revision += 1 }
    }
    /// Films that have never been cheaper than now, in the whole store.
    @Published private(set) var lows: [iTunesResult] = []
    /// Whether it is still working through the library.
    @Published private(set) var isRefreshing = false

    /// Changes with `facts` and `sets`. Comparing this is cheaper than comparing
    /// them.
    private(set) var revision = 0

    private let sources: FactSources
    private let archive: FactsArchive
    private let pacer: RequestPacer
    private let storefront: () -> String

    private var items: [LibraryItem] = []
    private var task: Task<Void, Never>? = nil
    private var saving: Task<Void, Never>? = nil
    private var loadedStorefront: String? = nil
    private var lowsChecked = Date.distantPast

    /// What failed, and when it can be tried again. Without this, one title the
    /// service cannot handle would be asked for over and over.
    private var retryAt: [String: Date] = [:]

    init(sources: FactSources, archive: FactsArchive, pacer: RequestPacer,
         storefront: (() -> String)? = nil) {
        self.sources = sources
        self.archive = archive
        self.pacer = pacer
        self.storefront = storefront ?? { Storefront.current }
    }

    subscript(_ item: LibraryItem) -> TitleFacts? { facts[item.iTunesID] }

    // MARK: - Working through the library

    /// Takes the library as it is now, and fetches what is missing or old. Call
    /// it whenever the library changes.
    func refresh(_ items: [LibraryItem]) {
        self.items = items
        guard task == nil, !items.isEmpty else { return }
        task = Task {
            await work()
            task = nil
            isRefreshing = false
        }
    }

    private enum Job {
        case store([String])
        case details([String], MediaType)
        case history([String], MediaType)
        case people([String: [String]])
        case set(CollectionSet.Kind, String)
        case show(String)

        /// What to hold back if it fails.
        var keys: [String] {
            switch self {
            case .store(let ids):       return ids.map { "store \($0)" }
            case .details(let ids, _):  return ids.map { "details \($0)" }
            case .history(let ids, _):  return ids.map { "history \($0)" }
            case .people(let ids):      return ids.values.joined().map { "people \($0)" }
            case .set(let kind, _):     return [kind.id]
            case .show(let id):         return [CollectionSet.Kind.show(id).id]
            }
        }
    }

    private func work() async {
        loadArchive()
        var failures = 0
        while let job = nextJob() {
            isRefreshing = true
            do {
                try await run(job)
                failures = 0
            } catch {
                guard !Task.isCancelled else { return }
                let failure = SearchFailure(error)
                for key in job.keys { retryAt[key] = pacer.now() + (failure == .unavailable ? 3_600 : 60) }
                failures += 1
                // Offline, or everything is down. The next change to the
                // library, or the next launch, starts again.
                if failure == .offline || failures == 4 { return }
            }
        }
    }

    /// The next thing to ask for: prices first, since they are what people look
    /// at, and wanted titles before owned ones.
    private func nextJob() -> Job? {
        let titles = items.filter { $0.holding.isWanted } + items.filter { !$0.holding.isWanted }

        func due(_ source: TitleFacts.Source) -> [LibraryItem] {
            titles.filter { item in
                guard canTry("\(source.rawValue) \(item.iTunesID)") else { return false }
                guard let checked = facts[item.iTunesID]?.checked[source] else { return true }
                return pacer.now().timeIntervalSince(checked) > Self.lifetime(of: source, isWanted: item.holding.isWanted)
            }
        }
        /// Films and seasons are asked for separately.
        func batch(_ due: [LibraryItem]) -> ([String], MediaType)? {
            due.first.map { first in
                (due.filter { $0.type == first.type }.prefix(PriceService.batchSize).map(\.iTunesID), first.type)
            }
        }

        let stale = due(.store)
        if !stale.isEmpty { return .store(stale.prefix(40).map(\.iTunesID)) }
        // Only a wanted title needs its past prices. The page of any other asks
        // for them when it is opened.
        if let (ids, type) = batch(due(.history).filter { $0.holding.isWanted }) { return .history(ids, type) }
        if let (ids, type) = batch(due(.details)) { return .details(ids, type) }

        var films: [String: [String]] = [:]
        for item in due(.people) where item.type == .film {
            guard let facts = facts[item.iTunesID], !facts.isBundle, let imdb = facts.imdbID else { continue }
            films[imdb, default: []].append(item.iTunesID)
            if films.count == WikidataService.batchSize { break }
        }
        if !films.isEmpty { return .people(films) }

        return nextSet()
    }

    private func nextSet() -> Job? {
        func isDue(_ kind: CollectionSet.Kind, days: Double) -> Bool {
            guard canTry(kind.id) else { return false }
            guard let set = sets[kind.id] else { return true }
            return pacer.now().timeIntervalSince(set.checked) > days * 86_400
        }
        let owned = items.filter { !$0.holding.isWanted }
        for item in owned {
            for series in facts[item.iTunesID]?.series ?? [] where isDue(.series(series.id), days: 30) {
                return .set(.series(series.id), series.name)
            }
            if let show = facts[item.iTunesID]?.showID, isDue(.show(show), days: 14) { return .show(show) }
        }
        if owned.contains(where: { $0.type == .film }), isDue(.bestPicture, days: 60) {
            return .set(.bestPicture, "Best Picture Winners")
        }
        return nil
    }

    private func canTry(_ key: String) -> Bool { retryAt[key].map { $0 <= pacer.now() } ?? true }

    /// How long an answer is good for.
    private static func lifetime(of source: TitleFacts.Source, isWanted: Bool) -> TimeInterval {
        let day: TimeInterval = 86_400
        switch source {
        // Apple changes prices overnight, mostly on Tuesdays.
        case .store:   return isWanted ? day / 4 : 3 * day
        case .history: return 3 * day
        case .details: return 7 * day
        case .people:  return 60 * day
        }
    }

    private func run(_ job: Job) async throws {
        switch job {
        case .store(let ids):
            try await pacer.waitInBackground(for: .apple)
            let titles = try await sources.store(ids)
            take(titles)
            // A title that has left the store has no price any more.
            // Only an answer that has some of the titles says so of the others:
            // an empty one can come of the wrong country, or of a fault.
            change(Set(ids).subtracting(titles.map(\.id)), .store) { _, facts in
                facts.price = nil
                facts.isGone = !titles.isEmpty
            }

        case .details(let ids, let type):
            try await pacer.waitInBackground(for: .cheapCharts)
            let found = Dictionary(try await sources.details(ids, type).map { ($0.storeID, $0) },
                                   uniquingKeysWith: { a, _ in a })
            change(Set(ids), .details) { id, facts in found[id].map { Self.apply($0, to: &facts) } }

        case .history(let ids, let type):
            try await pacer.waitInBackground(for: .cheapCharts)
            take(try await sources.history(ids, type), askedFor: ids)

        case .people(let films):
            try await pacer.waitInBackground(for: .wikidata)
            let found = Dictionary(try await sources.people(Array(films.keys)).map { ($0.imdbID, $0) },
                                   uniquingKeysWith: { a, _ in a })
            for (imdb, ids) in films {
                change(Set(ids), .people) { _, facts in found[imdb].map { Self.apply($0, to: &facts) } }
            }

        case .set(let kind, let name):
            try await pacer.waitInBackground(for: .wikidata)
            keep(try await sources.set(kind, name, pacer.now()), kind, name)

        case .show(let id):
            try await pacer.waitInBackground(for: .apple)
            let kind = CollectionSet.Kind.show(id)
            keep(CollectionSet.show(id: id, seasons: try await sources.seasons(id), now: pacer.now()), kind, "")
        }
    }

    // MARK: - Keeping what comes back

    /// Notes what the store says about titles, wherever it was asked for.
    func take(_ titles: [iTunesResult]) {
        let byID = Dictionary(titles.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let known = Set(items.map(\.iTunesID))
        change(Set(byID.keys).intersection(known), .store) { id, facts in
            byID[id].map { Self.apply($0, to: &facts) }
        }
    }

    private func take(_ histories: [PriceService.History], askedFor ids: [String]) {
        let found = Dictionary(histories.map { ($0.storeID, $0) }, uniquingKeysWith: { a, _ in a })
        change(Set(ids), .history) { id, facts in
            facts.lowest = found[id]?.lowest
            facts.highest = found[id]?.highest
        }
    }

    private static func apply(_ title: iTunesResult, to facts: inout TitleFacts) {
        facts.price = title.price
        facts.isGone = false
        facts.currency = title.currency
        facts.minutes = title.minutes
        facts.rating = title.rating
        facts.maker = title.maker
        facts.showID = title.showID
        facts.bundle = title.bundle
    }

    private static func apply(_ people: WikidataService.People, to facts: inout TitleFacts) {
        facts.directors = people.directors
        facts.cast = people.cast
        facts.series = people.series
        facts.oscars = people.oscars
    }

    private static func apply(_ details: PriceService.Details, to facts: inout TitleFacts) {
        facts.has4K = details.has4K
        facts.turned4K = details.turned4K
        facts.hasAtmos = details.hasAtmos
        facts.hdr = details.hdr
        facts.imdbID = details.imdbID
        facts.imdbRating = details.imdbRating
        facts.tomatoes = details.tomatoes
        facts.isBundle = details.isBundle
    }

    private func change(_ ids: Set<String>, _ source: TitleFacts.Source,
                        _ change: (String, inout TitleFacts) -> Void) {
        guard !ids.isEmpty else { return }
        var facts = facts
        for id in ids {
            var entry = facts[id] ?? TitleFacts()
            change(id, &entry)
            entry.checked[source] = pacer.now()
            facts[id] = entry
        }
        revision += 1
        self.facts = facts
        save()
    }

    /// Keeps a set. One that came to nothing is kept empty, or it would be asked
    /// for at every launch.
    private func keep(_ set: CollectionSet?, _ kind: CollectionSet.Kind, _ name: String) {
        sets[kind.id] = set ?? CollectionSet(kind: kind, name: name, members: [], checked: pacer.now())
        save()
    }

    // MARK: - Asked for by a page

    /// Everything about one title, for its page. Works for a search result too.
    func details(of title: iTunesResult) async -> TitleFacts {
        loadArchive()
        var entry = facts[title.id] ?? TitleFacts()
        /// Kept as well if it belongs to the library.
        func put(_ source: TitleFacts.Source, _ edit: (inout TitleFacts) -> Void) {
            edit(&entry)
            entry.checked[source] = pacer.now()
            guard items.contains(where: { $0.iTunesID == title.id }) else { return }
            change([title.id], source) { _, facts in edit(&facts) }
        }
        if title.price != nil { put(.store) { Self.apply(title, to: &$0) } }
        if entry.checked[.details] == nil {
            try? await pacer.waitForRoom(at: .cheapCharts, leaving: 6)
            if let found = try? await sources.details([title.id], title.type) {
                put(.details) { facts in found.first.map { Self.apply($0, to: &facts) } }
            }
        }
        if entry.checked[.people] == nil, !entry.isBundle, let imdb = entry.imdbID {
            try? await pacer.waitForRoom(at: .wikidata)
            if let found = try? await sources.people([imdb]) {
                put(.people) { facts in found.first.map { Self.apply($0, to: &facts) } }
            }
        }
        return entry
    }

    /// Every price a title has had, or nil if that cannot be had.
    func priceHistory(of id: String, type: MediaType) async -> PriceService.History? {
        try? await pacer.waitForRoom(at: .cheapCharts, leaving: 6)
        guard let history = try? await sources.history([id], type).first else { return nil }
        if facts[id] != nil { take([history], askedFor: [id]) }
        return history
    }

    /// A set, from what is kept or from its source.
    func set(_ kind: CollectionSet.Kind, name: String) async -> CollectionSet? {
        if let set = sets[kind.id], !set.members.isEmpty { return set }
        do {
            if case .show(let id) = kind {
                try await pacer.waitForRoom(at: .apple)
                keep(CollectionSet.show(id: id, seasons: try await sources.seasons(id), now: pacer.now()), kind, name)
            } else {
                try await pacer.waitForRoom(at: .wikidata)
                keep(try await sources.set(kind, name, pacer.now()), kind, name)
            }
        } catch {
            return nil
        }
        return sets[kind.id]
    }

    /// What this country's store has of the members given, by member.
    func inStore(_ members: [CollectionSet.Member]) async -> [String: iTunesResult] {
        var found: [String: iTunesResult] = [:]
        // An ID leads somewhere in its own country's store only, so all of them
        // are asked about.
        let ids = members.flatMap(\.storeIDs)
        var titles: [String: iTunesResult] = [:]
        for start in stride(from: 0, to: ids.count, by: 40) {
            try? await pacer.waitForRoom(at: .apple, leaving: 4)
            guard !Task.isCancelled else { return [:] }
            let answer = (try? await sources.store(Array(ids[start..<min(start + 40, ids.count)]))) ?? []
            for title in answer { titles[title.id] = title }
        }
        for member in members {
            let versions = member.storeIDs.compactMap { titles[$0] }
            found[member.id] = versions.filter { $0.price != nil }.min { $0.price! < $1.price! } ?? versions.first
        }
        return found
    }

    /// Fetches the store's lowest prices, twice a day at most.
    func loadLows() async {
        guard pacer.now().timeIntervalSince(lowsChecked) > 43_200 else { return }
        do {
            try await pacer.waitForRoom(at: .cheapCharts, leaving: 6)
            let ids = try await sources.lows(.film)
            try await pacer.waitForRoom(at: .apple, leaving: 4)
            lows = try await sources.store(Array(ids.prefix(40))).filter { $0.price != nil }
            lowsChecked = pacer.now()
        } catch {}
    }

    // MARK: - Shelves

    /// What the Discover page shows of the library.
    struct Shelves {
        let worthBuying: [LibraryItem]
        let gained4K: [LibraryItem]
        let gone: [LibraryItem]
        let sets: [SetProgress]
        let people: [Discovery.Person]
    }

    /// The last answers. Pages are drawn again at every move of focus, and going
    /// through a big library each time would be felt.
    private var lastShelves: (items: [LibraryItem], revision: Int, shelves: Shelves)?
    private var lastMatches: (query: String, items: [LibraryItem], revision: Int, found: [LibraryItem])?

    func shelves(for items: [LibraryItem]) -> Shelves {
        if let lastShelves, lastShelves.revision == revision, lastShelves.items == items { return lastShelves.shelves }
        let shelves = Shelves(worthBuying: Discovery.worthBuying(items, facts: facts),
                              gained4K: Discovery.gained4K(items, facts: facts),
                              gone: Discovery.gone(items, facts: facts),
                              sets: startedSets(in: items),
                              people: Discovery.people(items, facts: facts))
        lastShelves = (items, revision, shelves)
        return shelves
    }

    /// Titles in the library that go by a name, or have someone by that name.
    func matches(_ query: String, in items: [LibraryItem]) -> [LibraryItem] {
        if let last = lastMatches, last.query == query, last.revision == revision, last.items == items { return last.found }
        let found = Discovery.matches(query, in: items, facts: facts)
        lastMatches = (query, items, revision, found)
        return found
    }

    /// The sets someone has started and not finished, nearest to complete first.
    func startedSets(in library: [LibraryItem]) -> [SetProgress] {
        var started = sets.values.compactMap { set -> SetProgress? in
            if case .person = set.kind { return nil }
            let progress = SetProgress(set, library: library, facts: facts)
            return progress.owned > 0 && progress.total > 1 && !progress.isComplete ? progress : nil
        }
        started.sort {
            let (a, b) = (Double($0.owned) / Double($0.total), Double($1.owned) / Double($1.total))
            return a == b ? $0.set.name < $1.set.name : a > b
        }
        // Two series can come to the same thing: "The Lord of the Rings" and
        // "Middle-earth", for someone with those three films.
        var seen = Set<Set<String>>()
        return started.filter { seen.insert(Set($0.missing.map(\.id))).inserted }
    }

    // MARK: - Storage

    private func loadArchive() {
        let storefront = storefront()
        guard loadedStorefront != storefront else { return }
        loadedStorefront = storefront
        guard let contents = archive.load(), contents.storefront == storefront else { return }
        // What is here already is newer.
        facts.merge(contents.facts) { here, _ in here }
        sets.merge(contents.sets) { here, _ in here }
        revision += 1
    }

    private func save() {
        saving?.cancel()
        saving = Task {
            // Once for a run of changes.
            try? await pacer.sleep(3)
            guard !Task.isCancelled else { return }
            archive.save(.init(storefront: storefront(), facts: facts, sets: sets))
        }
    }
}
