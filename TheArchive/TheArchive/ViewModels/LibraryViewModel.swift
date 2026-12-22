import Foundation
import Combine
import Network

// The library's own sections. Hashable so it can key a @FocusState binding in
// the sidebar.
enum TypeFilter: Hashable, CaseIterable {
    case all, film, series

    /// Its name in the sidebar, and above the grid.
    var title: String {
        switch self {
        case .all:    return "All Titles"
        case .film:   return "Films"
        case .series: return "TV Shows"
        }
    }

    /// The same, inside a sentence. Lowercasing `title` would print "tv shows".
    var noun: String {
        switch self {
        case .all:    return "titles"
        case .film:   return "films"
        case .series: return "TV shows"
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
}

enum SortOrder { case az, za, yearNewest, yearOldest, newestAdded }

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published var items: [LibraryItem] = []
    @Published var typeFilter: TypeFilter = .all
    @Published var selectedGenre: String? = nil
    @Published var searchQuery: String = ""
    @Published var sortOrder: SortOrder = .az
    @Published var isLoading: Bool = false
    @Published var isOffline: Bool = false

    /// Set when the CloudKit fetch fails. Without this an error renders as the
    /// empty-library message, which tells users their library is empty when it
    /// actually failed to load and invites them to re-add titles they own.
    @Published var loadError: String? = nil

    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "archive.network")

    /// The page for a watchlist, or for the library section in `typeFilter`
    /// when no list is given. A list shows its films and TV shows together.
    func page(for list: Watchlist?, genre: String?) -> LibraryPage {
        let section = list.map { Self.scope(items, to: $0) }
            ?? Self.filter(items, type: typeFilter, genre: nil, query: "")
        let genres = Self.genrePills(from: section)
        let active = genre.flatMap { genres.contains($0) ? $0 : nil }
        let titles = Self.filter(section, type: .all, genre: active, query: searchQuery)
        return LibraryPage(titles: Self.sort(titles, by: sortOrder), genres: genres, genre: active)
    }

    func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isOffline = path.status != .satisfied
            }
        }
        monitor.start(queue: monitorQueue)
    }

    // MARK: - Static pure functions (testable without @MainActor)

    /// The titles in a watchlist.
    nonisolated static func scope(_ items: [LibraryItem], to list: Watchlist) -> [LibraryItem] {
        let ids = Set(list.itemIDs)
        return items.filter { ids.contains($0.iTunesID) }
    }

    nonisolated static func filter(_ items: [LibraryItem], type: TypeFilter, genre: String?, query: String) -> [LibraryItem] {
        items.filter { item in
            let matchesType: Bool = {
                switch type {
                case .all: return true
                case .film: return item.type == .film
                case .series: return item.type == .series
                }
            }()
            let matchesGenre = genre == nil || item.genres.contains(genre!)
            let matchesQuery = query.isEmpty || item.title.localizedCaseInsensitiveContains(query)
            return matchesType && matchesGenre && matchesQuery
        }
    }

    nonisolated static func sort(_ items: [LibraryItem], by order: SortOrder) -> [LibraryItem] {
        switch order {
        case .az:          return items.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        case .za:          return items.sorted { $0.title.localizedCompare($1.title) == .orderedDescending }
        case .yearNewest:  return items.sorted { $0.year > $1.year }
        case .yearOldest:  return items.sorted { $0.year < $1.year }
        case .newestAdded: return items.sorted { $0.dateAdded > $1.dateAdded }
        }
    }

    nonisolated static func genrePills(from items: [LibraryItem]) -> [String] {
        Array(Set(items.flatMap(\.genres))).sorted()
    }
}
