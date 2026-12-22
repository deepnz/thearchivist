import Foundation
import Combine

/// One row of results: the films, or the TV shows.
struct SearchRow: Identifiable, Equatable {
    enum Paging { case idle, loading, failed }

    let type: MediaType
    var titles: [iTunesResult]
    /// Whether the service has more of this kind than are shown.
    var hasMore: Bool
    var nextOffset: Int
    var paging: Paging = .idle

    var id: MediaType { type }
}

/// What one search found. The row with the better match comes first.
struct SearchResults: Equatable {
    let query: String
    var rows: [SearchRow]
}

/// Why a search could not be answered, for saying so and what to do about it.
enum SearchFailure: Equatable {
    case offline, busy
    /// The service failed or did not answer, which often passes at once.
    case unavailable

    init(_ error: Error) {
        switch error {
        case let error as URLError where [.notConnectedToInternet, .dataNotAllowed].contains(error.code):
            self = .offline
        case CheapChartsService.Failure.tooManyRequests, is iTunesLookupService.TooManyRequests:
            self = .busy
        default:
            self = .unavailable
        }
    }
}

/// Searches as the text in the field changes.
///
/// Each search has two stages: CheapCharts finds the titles and their iTunes
/// store IDs, then iTunes Lookup supplies the metadata that gets stored. The
/// iTunes Search API would do both, but no longer returns catalogue video; see
/// `CheapChartsService`.
@MainActor
final class SearchViewModel: ObservableObject {

    enum Phase: Equatable {
        /// Nothing typed.
        case idle
        /// The first answer is on its way.
        case searching
        case results(SearchResults)
        case noMatches(query: String)
        case failed(SearchFailure, query: String)
    }

    @Published private(set) var phase: Phase = .idle

    /// Whether an answer is on its way. Earlier results stay on screen
    /// meanwhile, so the page does not empty at every letter.
    @Published private(set) var isSearching = false

    /// The watchlist someone set out to add to, when they came to Search from
    /// it. A title opened from the results then offers that list first.
    @Published var targetListID: String? = nil

    /// The text in the field.
    private(set) var query = ""

    private let services: TitleSearch
    private let now: () -> Date
    private let sleep: (TimeInterval) async throws -> Void

    private var pacer = SearchPacer()
    private var search: (key: String, task: Task<Void, Never>)? = nil
    /// Whether that search is still waiting for typing to pause.
    private var isWaiting = false
    private var pages: [MediaType: Task<Void, Never>] = [:]

    /// Answers so far, so deleting a letter brings back the last one at once.
    private var answers: [String: SearchResults] = [:]
    /// Titles looked up so far. The next letter finds many of the same ones.
    private var known: [String: iTunesResult] = [:]

    /// The clock can be replaced for tests.
    init(services: TitleSearch,
         now: @escaping () -> Date = { Date() },
         sleep: @escaping (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.services = services
        self.now = now
        self.sleep = sleep
    }

    // MARK: - Searching

    /// Takes the text after each change to it, and searches when typing pauses.
    func textChanged(to text: String) {
        query = text
        startSearch(asked: false)
    }

    /// Searches without waiting: the keyboard's Search key, or Try Again.
    func searchNow() {
        startSearch(asked: true)
    }

    /// Runs a failed search again, now that there is a connection.
    func connectionRestored() {
        if case .failed = phase { searchNow() }
    }

    private func startSearch(asked: Bool) {
        let text = query.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let key = text.lowercased()

        // Adding a space, or pressing Search, changes nothing once the search
        // for this text has been sent.
        if let search, search.key == key, !asked || !isWaiting { return }
        search?.task.cancel()
        search = nil
        pages.values.forEach { $0.cancel() }
        pages = [:]

        guard !text.isEmpty else {
            phase = .idle
            isSearching = false
            return
        }
        if let answer = answers[key] {
            show(answer)
            return
        }

        isSearching = true
        isWaiting = !asked
        if case .results = phase {} else { phase = .searching }
        search = (key, Task { await run(text, key: key, asked: asked) })
    }

    private func run(_ text: String, key: String, asked: Bool) async {
        do {
            if !asked { try await sleep(pacer.delayWhileTyping(text, at: now())) }
            try Task.checkCancellation()
            isWaiting = false
            let answer = try await results(for: text)
            guard !Task.isCancelled else { return }
            if answers.count >= 60 { (answers, known) = ([:], [:]) }
            answers[key] = answer
            search = nil
            show(answer)
        } catch {
            // A newer search cancelled this one and now owns the page.
            guard !Task.isCancelled else { return }
            search = nil
            isSearching = false
            phase = .failed(SearchFailure(error), query: text)
        }
    }

    private func show(_ answer: SearchResults) {
        isSearching = false
        phase = answer.rows.isEmpty ? .noMatches(query: answer.query) : .results(answer)
    }

    private func results(for text: String) async throws -> SearchResults {
        let page = try await findBoth(text)
        let ranked = SearchRanking.rank(page.candidates, for: text)
        let titles = try await lookUp(ranked)

        var rows = MediaType.allCases.compactMap { type -> SearchRow? in
            let found = titles.filter { $0.type == type }
            guard !found.isEmpty else { return nil }
            return SearchRow(type: type, titles: found, hasMore: page.more.contains(type),
                             nextOffset: CheapChartsService.pageSize)
        }
        // Films come first unless a TV show matches better: "the office" is a
        // show, and no film has quite that name.
        func bestMatch(_ type: MediaType) -> SearchRanking.Match {
            ranked.first { $0.type == type }.map { SearchRanking.match($0, text) } ?? .loose
        }
        if bestMatch(.series) < bestMatch(.film) { rows.reverse() }
        return SearchResults(query: text, rows: rows)
    }

    /// The first page of films and of TV shows: in one request, or in two if one
    /// would be slow or has failed.
    private func findBoth(_ text: String) async throws -> CheapChartsService.Page {
        if !CheapChartsService.isSlowTogether(text) {
            do {
                try await waitForRoom(at: .cheapCharts)
                return try await services.find(text, .all, 0)
            } catch where SearchFailure(error) == .unavailable {}
        }
        async let films = find(text, .movies, offset: 0)
        async let shows = find(text, .seasons, offset: 0)
        let pages = try await [films, shows]
        return .init(candidates: pages.flatMap(\.candidates),
                     more: pages.reduce(into: []) { $0.formUnion($1.more) })
    }

    /// Asks CheapCharts for one kind of title.
    private func find(_ text: String, _ kind: CheapChartsService.ItemType,
                      offset: Int) async throws -> CheapChartsService.Page {
        try await ask(.cheapCharts) { try await services.find(text, kind, offset) }
    }

    /// Sends a request when its service has room for it, and once more if the
    /// service fails or does not answer.
    private func ask<Answer>(_ service: SearchPacer.Service, leaving reserve: Int = 0,
                             _ request: () async throws -> Answer) async throws -> Answer {
        try await waitForRoom(at: service, leaving: reserve)
        do {
            return try await request()
        } catch where SearchFailure(error) == .unavailable {
            try await sleep(1)
            try await waitForRoom(at: service, leaving: reserve)
            return try await request()
        }
    }

    /// Waits until a service can take another request, and counts it as sent.
    private func waitForRoom(at service: SearchPacer.Service, leaving reserve: Int = 0) async throws {
        // Looks again after waiting: another request may have been faster.
        while case let delay = pacer.delay(before: service, at: now(), leaving: reserve), delay > 0 {
            try await sleep(delay)
        }
        try Task.checkCancellation()
        pacer.record(service, at: now())
    }

    private func lookUp(_ candidates: [CheapChartsService.Candidate]) async throws -> [iTunesResult] {
        let titles = try await lookUp(candidates.map(\.storeID))

        // The store gives some titles no date, or one years ahead: the Star
        // Wars trilogy is out in 2030. CheapCharts has a real year for those.
        let years = Dictionary(candidates.map { ($0.storeID, $0.year) }, uniquingKeysWith: { first, _ in first })
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: now())
        return titles.map { title in
            guard title.year == 0 || title.year > thisYear,
                  let year = years[title.id] ?? nil else { return title }
            var title = title
            title.year = year
            return title
        }
    }

    /// What the store says about titles, in one request for those not seen yet.
    private func lookUp(_ ids: [String], leaving reserve: Int = 0) async throws -> [iTunesResult] {
        let unseen = ids.filter { known[$0] == nil }
        if !unseen.isEmpty {
            let titles = try await ask(.apple, leaving: reserve) { try await services.lookUp(unseen) }
            for title in titles { known[title.id] = title }
        }
        try Task.checkCancellation()
        return ids.compactMap { known[$0] }
    }

    /// What the store says about a title in the library, which keeps only what
    /// it takes to list it. Nil if that cannot be had: the title's page does
    /// without.
    func details(of id: String) async -> iTunesResult? {
        // Searches go first, so this leaves them nearly half the limit.
        try? await lookUp([id], leaving: 8).first
    }

    // MARK: - Longer rows

    /// Fetches the next page of a row. Called as its last posters appear, and
    /// by Try Again when a page has failed.
    func loadMore(_ type: MediaType) {
        guard case .results(let results) = phase,
              let row = results.rows.first(where: { $0.type == type }),
              row.hasMore, row.paging != .loading else { return }
        update(type, of: results.query) { $0.paging = .loading }
        pages[type] = Task { await loadPages(of: row, for: results.query) }
    }

    private func loadPages(of row: SearchRow, for query: String) async {
        let shown = Set(row.titles.map(\.id))
        var offset = row.nextOffset
        do {
            // A page can turn out to hold nothing new. Stopping there would end
            // the row early, since only a new poster asks for another page.
            while true {
                let page = try await find(query, .init(row.type), offset: offset)
                let ranked = SearchRanking.rank(page.candidates, for: query)
                let titles = try await lookUp(ranked).filter { !shown.contains($0.id) }
                try Task.checkCancellation()
                offset += CheapChartsService.pageSize

                let hasMore = page.more.contains(row.type)
                guard !titles.isEmpty || !hasMore else { continue }
                update(row.type, of: query) {
                    $0.titles += titles
                    $0.hasMore = hasMore
                    $0.nextOffset = offset
                    $0.paging = .idle
                }
                return
            }
        } catch {
            guard !Task.isCancelled else { return }
            update(row.type, of: query) { $0.paging = .failed }
        }
    }

    /// Changes one row, if the results are still the ones it belongs to.
    private func update(_ type: MediaType, of query: String, _ change: (inout SearchRow) -> Void) {
        guard case .results(var results) = phase, results.query == query,
              let i = results.rows.firstIndex(where: { $0.type == type }) else { return }
        change(&results.rows[i])
        phase = .results(results)
        if results.rows[i].paging == .idle { answers[query.lowercased()] = results }
    }
}
