import Foundation

/// Where the library and the watchlists are kept.
///
/// CloudKit in the app. The view models depend on this rather than on CloudKit,
/// so what they do when a save is slow, fails or arrives out of order can be
/// tested without an iCloud account.
protocol LibraryStore: AnyObject {

    /// The next catalogue ID for a film or a TV show, numbered above `highest`,
    /// the highest number already in the library. Returns a placeholder without
    /// a number when none can be had, which `LibraryItem.catalogNumber` tells
    /// apart.
    func nextCatalogID(type: MediaType, above highest: Int) async -> String

    /// Saves a title and returns it as stored. Callers must keep what it
    /// returns: it carries the record that the next save updates, and what
    /// another Apple TV changed since this one loaded the title.
    func saveItem(_ item: LibraryItem) async throws -> LibraryItem
    func deleteItem(_ item: LibraryItem) async throws

    /// Saves a list and returns it as stored, as `saveItem`.
    func saveWatchlist(_ list: Watchlist) async throws -> Watchlist
    func deleteWatchlist(_ list: Watchlist) async throws
}

#if DEBUG && targetEnvironment(simulator)
/// Stands in for CloudKit in the simulator, which has no iCloud account.
///
/// Every CloudKit call fails there, so an added title used to wait four seconds
/// for a number it never got. `SimDevStore` writes the library to a file
/// whenever it changes, which leaves nothing to save here.
final class SimulatorStore: LibraryStore {

    func nextCatalogID(type: MediaType, above highest: Int) async -> String {
        CloudKitService.formatCatalogID(type: type, count: highest + 1)
    }

    func saveItem(_ item: LibraryItem) async throws -> LibraryItem { item }
    func deleteItem(_ item: LibraryItem) async throws {}
    func saveWatchlist(_ list: Watchlist) async throws -> Watchlist { list }
    func deleteWatchlist(_ list: Watchlist) async throws {}
}
#endif
