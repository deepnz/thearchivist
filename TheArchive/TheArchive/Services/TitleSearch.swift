import Foundation

/// The two services behind search, as one replaceable value, so the search page
/// can be tested without a network.
struct TitleSearch {
    /// Finds titles by name. CheapCharts does this: see `CheapChartsService`
    /// for why it is not Apple.
    var find: (_ query: String, _ kind: CheapChartsService.ItemType, _ offset: Int) async throws -> CheapChartsService.Page

    /// Resolves store IDs to what the app shows and stores. Apple does this, so
    /// the artwork, title and deep link agree with the store.
    var lookUp: (_ ids: [String]) async throws -> [iTunesResult]

    static let live = TitleSearch(
        find: { try await CheapChartsService.search(query: $0, itemType: $1, offset: $2) },
        lookUp: { try await iTunesLookupService.lookup(ids: $0) }
    )
}
