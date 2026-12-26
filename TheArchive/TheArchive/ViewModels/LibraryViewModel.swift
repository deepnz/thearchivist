import Foundation
import Combine
import Network

// The library's own sections. Hashable so it can key a @FocusState binding in
// the sidebar.
nonisolated enum TypeFilter: Hashable, CaseIterable {
    case all, film, series, wanted

    /// Its name in the sidebar, and above the grid.
    var title: String {
        switch self {
        case .all:    return "All Titles"
        case .film:   return "Films"
        case .series: return "TV Shows"
        case .wanted: return "Wanted"
        }
    }

    /// The same, inside a sentence. Lowercasing `title` would print "tv shows".
    var noun: String {
        switch self {
        case .all:    return "titles"
        case .film:   return "films"
        case .series: return "TV shows"
        case .wanted: return "wanted titles"
        }
    }
}

/// What the Library page shows for one section: its titles, and the genres to
/// offer for them.
struct LibraryPage {
    let titles: [LibraryItem]
    let genres: [String]
    /// The genre applied. Nil when the section has no title in the chosen one:
    /// applying it anyway would empty the grid, with no visible pill to clear it.
    let genre: String?
    /// The decades its titles are from, newest first.
    var decades: [Int] = []
    /// Whether the section has titles that the filter or the genre hides.
    var isNarrowed = false
}

nonisolated enum SortOrder: CaseIterable {
    case az, za, yearNewest, yearOldest, newestAdded, lastWatched, stars, rating, shortest, cheapest

    /// Whether it goes by what the services say about a title.
    var needsFacts: Bool { [.rating, .shortest, .cheapest].contains(self) }

    /// Its name in the menu.
    var title: String {
        switch self {
        case .az:          return "A–Z"
        case .za:          return "Z–A"
        case .yearNewest:  return "Year: Newest"
        case .yearOldest:  return "Year: Oldest"
        case .newestAdded: return "Newest Added"
        case .lastWatched: return "Last Watched"
        case .stars:       return "My Stars"
        case .rating:      return "IMDb Rating"
        case .shortest:    return "Shortest"
        case .cheapest:    return "Lowest Price"
        }
    }

    /// Its name on the button, where there is less room.
    var shortTitle: String {
        switch self {
        case .az:          return "A–Z"
        case .za:          return "Z–A"
        case .yearNewest:  return "NEWEST"
        case .yearOldest:  return "OLDEST"
        case .newestAdded: return "RECENT"
        case .lastWatched: return "WATCHED"
        case .stars:       return "STARS"
        case .rating:      return "IMDB"
        case .shortest:    return "SHORTEST"
        case .cheapest:    return "PRICE"
        }
    }
}

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published var items: [LibraryItem] = []
    @Published var typeFilter: TypeFilter = .all
    @Published var selectedGenre: String? = nil
    @Published var searchQuery: String = ""
    @Published var sortOrder: SortOrder = .az
    @Published var filter = LibraryFilter()
    @Published var isLoading: Bool = false
    /// Whether the store has been read, so that no titles means none.
    @Published private(set) var hasLoaded = false
    @Published var isOffline: Bool = false

    /// Set when the CloudKit fetch fails. Without this an error renders as the
    /// empty-library message, which tells users their library is empty when it
    /// actually failed to load and invites them to re-add titles they own.
    @Published var loadError: String? = nil

    /// Reads the library and the watchlists from the store again. The app sets
    /// it, since it loads them together.
    var reload: () -> Void = {}

    /// Titles whose latest change has not reached the store.
    @Published private(set) var unsavedIDs: Set<String> = []

    /// A title that could not be removed and is back in the library. Cleared
    /// by the page that says so.
    @Published var removalFailure: LibraryItem? = nil

    /// What the services say about the titles, for sorting and filtering by it.
    /// The app sets it.
    var facts: FactsViewModel? = nil

    private struct NotLoaded: Error {}

    private let store: LibraryStore
    private let queue = SaveQueue()

    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "archive.network")

    init(store: LibraryStore) {
        self.store = store
        queue.onFailuresChanged = { [weak self] in self?.unsavedIDs = $0 }
    }

    /// Everything that decides a page.
    private struct PageRequest: Equatable {
        let items: [LibraryItem]
        let list: Watchlist?
        let type: TypeFilter
        let genre: String?
        let query: String
        let order: SortOrder
        let filter: LibraryFilter
        /// Changes with the facts, and stays at 0 where they make no difference:
        /// they arrive every few seconds while the library is being looked up.
        let factsRevision: Int
        let hasFailed: Bool
        /// Whether to take in everything, owned and wanted alike.
        var isWhole = false
    }

    /// The last page made. Pages are drawn again at every move of focus, and
    /// sorting a few hundred titles by name takes most of a frame.
    private var lastPage: (request: PageRequest, page: LibraryPage)?

    /// The page for a watchlist, or for the library section in `typeFilter`
    /// when no list is given. A list shows its films and TV shows together.
    func page(for list: Watchlist?, genre: String?) -> LibraryPage {
        let needsFacts = sortOrder.needsFacts || filter.needsFacts
        return page(PageRequest(items: items, list: list, type: typeFilter, genre: genre,
                                query: searchQuery, order: sortOrder, filter: filter,
                                factsRevision: needsFacts ? facts?.revision ?? 0 : 0,
                                hasFailed: loadError != nil))
    }

    /// Every title, in the order the library is sorted in.
    var sortedTitles: [LibraryItem] {
        page(PageRequest(items: items, list: nil, type: .all, genre: nil,
                         query: "", order: sortOrder, filter: LibraryFilter(),
                         factsRevision: sortOrder.needsFacts ? facts?.revision ?? 0 : 0,
                         hasFailed: false, isWhole: true)).titles
    }

    private func page(_ request: PageRequest) -> LibraryPage {
        if let lastPage, lastPage.request == request { return lastPage.page }
        let page = Self.makePage(request, facts: facts?.facts ?? [:])
        lastPage = (request, page)
        return page
    }

    private static func makePage(_ request: PageRequest, facts: [String: TitleFacts]) -> LibraryPage {
        // The page then says that the library failed to load. Showing what was
        // added since would look like the rest had gone.
        guard !request.hasFailed else { return LibraryPage(titles: [], genres: [], genre: nil) }
        let section = request.isWhole ? request.items
            : request.list.map { scope(request.items, to: $0) } ?? self.section(request.items, request.type)
        let filtered = request.filter.isActive
            ? section.filter { request.filter.matches($0, facts[$0.iTunesID]) } : section
        let genres = genrePills(from: filtered)
        let active = request.genre.flatMap { genres.contains($0) ? $0 : nil }
        let titles = filter(filtered, type: .all, genre: active, query: request.query)
        return LibraryPage(titles: sort(titles, by: request.order, facts: facts), genres: genres, genre: active,
                           decades: Set(section.compactMap { LibraryFilter.decade(of: $0.year) }).sorted(by: >),
                           isNarrowed: titles.count < section.count)
    }

    func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isOffline = path.status != .satisfied
            }
        }
        monitor.start(queue: monitorQueue)
    }

    // MARK: - Editing
    //
    // Each edit shows at once and is saved behind it, so no page waits on the
    // network. A page closed straight after an edit does not stop the save.

    /// The library's copy of a title, by its store ID.
    func item(iTunesID: String) -> LibraryItem? {
        items.first { $0.iTunesID == iTunesID }
    }

    /// Adds a title from the store, unless it is already in the library. The
    /// catalogue number follows when the store has handed one out.
    @discardableResult
    func add(_ result: iTunesResult, isWanted: Bool = false) -> LibraryItem {
        // Checked and added in one step. The number used to be fetched first,
        // and pressing Add twice in those seconds added the title twice.
        if let existing = item(iTunesID: result.id) { return existing }
        let item = LibraryItem(
            id: UUID().uuidString,
            catalogID: CloudKitService.fallbackCatalogID(type: result.type),
            iTunesID: result.id,
            title: result.title,
            year: result.year,
            type: result.type,
            artworkURL: result.artworkURL,
            // Apple's own genre seeds the tags, so a title arrives filterable
            // rather than untagged. The title page can change it.
            genres: result.tags,
            watched: false,
            dateAdded: Date(),
            holding: Holding(isWanted: isWanted)
        )
        items.append(item)
        save(item.id)
        return item
    }

    /// Changes a title and saves it.
    func update(_ id: String, _ change: (inout LibraryItem) -> Void) {
        guard let i = index(of: id) else { return }
        var item = items[i]
        change(&item)
        guard item != items[i] else { return }
        items[i] = item
        save(id)
    }

    /// Takes a title out of the library. If the store cannot delete it, it
    /// comes back, and `onFailure` runs.
    func remove(_ item: LibraryItem, onFailure: @escaping () -> Void = {}) {
        guard let i = index(of: item.id) else { return }
        let removed = items.remove(at: i)
        guard removed.ckRecord != nil || queue.isRunning(removed.id) else {
            // It never reached the store, so there is nothing to delete there.
            queue.forget(removed.id)
            return
        }
        queue.send(removed.id) { [weak self] in
            guard let self else { return }
            do {
                try await store.deleteItem(removed)
            } catch {
                // Added again in the meantime, it is not to come back twice.
                guard self.item(iTunesID: removed.iTunesID) == nil else { return }
                items.append(removed)
                removalFailure = removed
                onFailure()
            }
        }
    }

    /// Takes in the library as the store has it, keeping what was added here
    /// while it could not be loaded.
    func load(_ stored: [LibraryItem]) {
        let known = Set(stored.map(\.iTunesID))
        items = stored + items.filter { !known.contains($0.iTunesID) }
        hasLoaded = true
        loadError = nil
        // Titles saved while no number could be had get one now.
        for item in items where item.catalogNumber == nil { save(item.id) }
        queue.retryFailed()
    }

    /// Sends the changes that could not be saved again. If the library failed to
    /// load, it does that first, and `load` sends them.
    func retryUnsaved() {
        if loadError == nil { queue.retryFailed() } else { reload() }
    }

    private func save(_ id: String) {
        queue.send(id) { [weak self] in try await self?.sendToStore(id) }
    }

    /// Saves a title as it is now, giving it a catalogue number first if it is
    /// waiting for one.
    private func sendToStore(_ id: String) async throws {
        guard let waiting = item(id) else { return }
        // Until the library has loaded, a title added here can be one that is in
        // the store already, and would be there twice.
        guard hasLoaded else { throw NotLoaded() }
        if waiting.catalogNumber == nil {
            let highest = items.filter { $0.type == waiting.type }.compactMap(\.catalogNumber).max() ?? 0
            let catalogID = await store.nextCatalogID(type: waiting.type, above: highest)
            if let i = index(of: id) { items[i].catalogID = catalogID }
        }
        guard let item = item(id) else { return }
        let saved = try await store.saveItem(item)
        // An edit made while the save was on its way stays, and has its own save
        // waiting. The rest is as stored, with what another Apple TV changed.
        if let i = index(of: id) { items[i] = items[i].rebased(onto: saved, since: item) }
    }

    private func item(_ id: String) -> LibraryItem? { items.first { $0.id == id } }
    private func index(of id: String) -> Int? { items.firstIndex { $0.id == id } }

    // MARK: - Static pure functions (testable without @MainActor)

    /// The titles in a watchlist.
    nonisolated static func scope(_ items: [LibraryItem], to list: Watchlist) -> [LibraryItem] {
        let ids = Set(list.itemIDs)
        return items.filter { ids.contains($0.iTunesID) }
    }

    /// The titles in a section of the library. All but Wanted are what someone
    /// owns: a shelf with films on it that are not there is no use.
    nonisolated static func section(_ items: [LibraryItem], _ type: TypeFilter) -> [LibraryItem] {
        guard type != .wanted else { return items.filter(\.holding.isWanted) }
        return filter(items.filter { !$0.holding.isWanted }, type: type, genre: nil, query: "")
    }

    nonisolated static func filter(_ items: [LibraryItem], type: TypeFilter, genre: String?, query: String) -> [LibraryItem] {
        items.filter { item in
            let matchesType: Bool = {
                switch type {
                case .all: return true
                case .film: return item.type == .film
                case .series: return item.type == .series
                case .wanted: return item.holding.isWanted
                }
            }()
            let matchesGenre = genre == nil || item.genres.contains(genre!)
            let matchesQuery = query.isEmpty || item.title.localizedCaseInsensitiveContains(query)
            return matchesType && matchesGenre && matchesQuery
        }
    }

    nonisolated static func sort(_ items: [LibraryItem], by order: SortOrder,
                                 facts: [String: TitleFacts] = [:]) -> [LibraryItem] {
        if case .newestAdded = order { return items.sorted { $0.dateAdded > $1.dateAdded } }

        /// What it is sorted by, the lowest first. Nil goes last, in either case:
        /// it means that nothing is known, not that there is little of it.
        func key(_ item: LibraryItem) -> Double? {
            switch order {
            case .lastWatched: return item.holding.lastWatched.map { -$0.timeIntervalSince1970 }
            case .stars:       return item.holding.stars.map { -Double($0) }
            case .rating:      return facts[item.iTunesID]?.imdbRating.map { -$0 }
            case .shortest:    return facts[item.iTunesID]?.minutes.map(Double.init)
            case .cheapest:    return facts[item.iTunesID]?.price
            default:           return nil
            }
        }

        // By what a card shows: the name, then the season. By the store's whole
        // titles, "Planet Earth, Series 1" came after "Planet Earth III".
        struct Entry {
            let item: LibraryItem
            let name: String
            let season: Double
            let key: Double
        }
        let entries = items.map { item in
            let title = SeasonTitle(item.title, type: item.type)
            // A complete-series set has no number and follows the seasons.
            return Entry(item: item, name: title.show, season: title.order ?? .infinity,
                         key: key(item) ?? .infinity)
        }
        func isAhead(_ lhs: Entry, _ rhs: Entry) -> Bool {
            // Reads numbers as numbers, as the Finder does.
            let names = lhs.name.localizedStandardCompare(rhs.name)
            if names != .orderedSame { return names == .orderedAscending }
            if lhs.season != rhs.season { return lhs.season < rhs.season }
            // Two films can share a name.
            return (lhs.item.year, lhs.item.title) < (rhs.item.year, rhs.item.title)
        }
        return entries.sorted { lhs, rhs in
            if lhs.key != rhs.key { return lhs.key < rhs.key }
            switch order {
            case .za:
                return isAhead(rhs, lhs)
            case .yearNewest where lhs.item.year != rhs.item.year:
                return lhs.item.year > rhs.item.year
            case .yearOldest where lhs.item.year != rhs.item.year:
                return lhs.item.year < rhs.item.year
            default:
                // Titles from one year read A to Z.
                return isAhead(lhs, rhs)
            }
        }
        .map(\.item)
    }

    nonisolated static func genrePills(from items: [LibraryItem]) -> [String] {
        Array(Set(items.flatMap(\.genres))).sorted()
    }
}
