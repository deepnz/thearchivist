import Foundation

/// Where the facts about titles come from, as one replaceable value, so what is
/// done with them can be tested without a network.
struct FactSources {
    var store: (_ ids: [String]) async throws -> [iTunesResult]
    var seasons: (_ showID: String) async throws -> [iTunesResult]
    var details: (_ ids: [String], _ type: MediaType) async throws -> [PriceService.Details]
    var history: (_ ids: [String], _ type: MediaType) async throws -> [PriceService.History]
    var lows: (_ type: MediaType) async throws -> [String]
    var people: (_ imdbIDs: [String]) async throws -> [WikidataService.People]
    var set: (_ kind: CollectionSet.Kind, _ name: String, _ now: Date) async throws -> CollectionSet?

    static let live = FactSources(
        store: { try await iTunesLookupService.lookup(ids: $0) },
        seasons: { try await iTunesLookupService.contents(of: $0, .seasons) },
        details: { try await PriceService.details(ids: $0, type: $1) },
        history: { try await PriceService.history(ids: $0, type: $1) },
        lows: { try await PriceService.lows(type: $0) },
        people: { try await WikidataService.people(imdbIDs: $0) },
        set: { try await WikidataService.set($0, name: $1, now: $2) }
    )
}

/// Keeps what was fetched from one launch to the next.
///
/// In the caches folder, which tvOS may empty when space runs short. All of it
/// can be fetched again.
struct FactsArchive {
    nonisolated struct Contents: Codable {
        /// Prices and IDs belong to one country's store.
        var storefront: String
        var facts: [String: TitleFacts] = [:]
        var sets: [String: CollectionSet] = [:]
    }

    var load: () -> Contents?
    var save: (Contents) -> Void

    static let none = FactsArchive(load: { nil }, save: { _ in })

    static let live: FactsArchive = {
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("title-facts.json")
        return FactsArchive(
            load: { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Contents.self, from: $0) } },
            save: { contents in
                // A big library makes a file of a megabyte or so.
                Task.detached(priority: .utility) {
                    guard let data = try? JSONEncoder().encode(contents) else { return }
                    try? data.write(to: file, options: .atomic)
                }
            })
    }()
}
