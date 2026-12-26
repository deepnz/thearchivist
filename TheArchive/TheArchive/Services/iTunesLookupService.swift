import Foundation

/// Resolves iTunes store IDs to the fields the library stores.
///
/// Lookup is unaffected by the search-index gaps that made `CheapChartsService`
/// necessary: every ID that service returns resolves here, with canonical title,
/// artwork and genre. Keeping Apple as the source of the stored metadata means
/// the deep link, the artwork and the title all agree with the store the user
/// is sent to.
enum iTunesLookupService {

    private static let base = "https://itunes.apple.com/lookup"

    /// Lookup accepts a comma-separated id list, so a page of search results,
    /// 20 films and 20 seasons, costs one request.
    private static let batchSize = 40

    /// Apple refuses requests past about 20 a minute, with 403 or 429.
    nonisolated struct TooManyRequests: Error {}

    /// `country` must match the storefront the IDs came from. A US ID returns
    /// nothing from a German lookup and vice versa.
    static func lookupURL(ids: [String], country: String = Storefront.current) -> URL? {
        guard !ids.isEmpty else { return nil }
        var components = URLComponents(string: base)
        components?.queryItems = [
            URLQueryItem(name: "id", value: ids.joined(separator: ",")),
            URLQueryItem(name: "country", value: country.uppercased()),
        ]
        return components?.url
    }

    /// Looks up every ID and returns the resolved titles, ordered to match
    /// `ids`. IDs that do not resolve are dropped rather than surfaced as
    /// placeholders: a row with no artwork or year is worse than no row.
    static func lookup(ids: [String]) async throws -> [iTunesResult] {
        guard !ids.isEmpty else { return [] }

        var resolved: [String: iTunesResult] = [:]
        for batch in stride(from: 0, to: ids.count, by: batchSize).map({
            Array(ids[$0..<min($0 + batchSize, ids.count)])
        }) {
            guard let url = lookupURL(ids: batch) else { continue }
            for result in try await request(url) {
                resolved[result.id] = result
            }
        }

        return ids.compactMap { resolved[$0] }
    }

    /// What to list beneath a title.
    nonisolated enum Contents: String {
        /// The seasons of a show.
        case seasons = "tvSeason"
        /// The films in a bundle.
        case films = "movie"
    }

    static func contentsURL(of id: String, _ contents: Contents, country: String = Storefront.current) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = [
            URLQueryItem(name: "id", value: id),
            URLQueryItem(name: "entity", value: contents.rawValue),
            URLQueryItem(name: "country", value: country.uppercased()),
            // Fifty by default, which a long-running show passes.
            URLQueryItem(name: "limit", value: "200"),
        ]
        return components?.url
    }

    /// Everything the store sells of a show, or every film in a bundle.
    static func contents(of id: String, _ contents: Contents) async throws -> [iTunesResult] {
        guard let url = contentsURL(of: id, contents) else { return [] }
        return try await request(url).filter { $0.id != id }
    }

    private static func request(_ url: URL) async throws -> [iTunesResult] {
        let request = URLRequest(url: url, timeoutInterval: TitleSearch.timeout)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            if status == 403 || status == 429 { throw TooManyRequests() }
            throw URLError(.badServerResponse)
        }
        return try parse(data)
    }

    static func parse(_ data: Data) throws -> [iTunesResult] {
        try JSONDecoder().decode(iTunesSearchResponse.self, from: data).results
    }
}
