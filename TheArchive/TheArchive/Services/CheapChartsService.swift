import Foundation

/// Title discovery.
///
/// This exists because the iTunes Search API stopped returning catalogue video.
/// Searching it for "Good Will Hunting" or "Spirited Away" yields nothing even
/// at limit=200, while iTunes Lookup finds the same films instantly by ID — the
/// titles are in the store but absent from the search index. Television is
/// worse than absent: "Game of Thrones" returns season 8 and the complete-series
/// bundle, never seasons 1-7, and `offset` is ignored so there is no way to page
/// to them.
///
/// CheapCharts indexes the same storefronts and returns the iTunes store ID, so
/// it stands in for the discovery step only. `iTunesLookupService` still
/// supplies every field the library stores. Their API is documented for this
/// use at https://www.cheapcharts.com/llms.txt ("This API is free to use and
/// specifically designed for AI agents, LLMs, and automated tools").
enum CheapChartsService {

    private static let base = "https://buster.cheapcharts.de/v1/gptapi/Search.php"

    /// The documented cap is 20; asking for more is silently clamped. It
    /// counts each kind by itself: "all" returns up to 20 films and 20 seasons.
    static let pageSize = 20

    /// What to look for. Values match the service's `itemType`.
    nonisolated enum ItemType: String {
        case all, movies, seasons

        init(_ type: MediaType) {
            self = type == .film ? .movies : .seasons
        }
    }

    nonisolated enum Failure: Error, Equatable {
        /// The search went through and the service could not run it, which it
        /// says inside an HTTP 200 answer. Read as an empty result, that told
        /// people that The Office does not exist. See `isSlowTogether`.
        case searchFailed
        /// More than 30 requests in a minute.
        case tooManyRequests
    }

    /// One page of hits.
    nonisolated struct Page: Equatable {
        let candidates: [Candidate]
        /// The kinds with another page after this one.
        let more: Set<MediaType>
    }

    /// A search hit, carrying only what is needed to look the title up.
    ///
    /// The wire-format types in this file are nonisolated: they are plain
    /// values, and under the target's default main-actor isolation their
    /// conformances could otherwise only be used on the main actor.
    nonisolated struct Candidate: Equatable {
        let storeID: String
        let title: String
        let year: Int?
        let type: MediaType
    }

    /// Whether films and TV shows are better asked for separately.
    ///
    /// With the word "the" in it, a search of "all" takes the service about
    /// three seconds, and often fails. Films and seasons by themselves take one
    /// second each. (December 2026: 14 of 35 failed, against 1 of 40. Without
    /// the word, "all" took one second as well, and none of 14 failed.)
    static func isSlowTogether(_ query: String) -> Bool {
        query.lowercased().split(separator: " ").contains("the")
    }

    static func searchURL(
        query: String,
        itemType: ItemType = .all,
        offset: Int = 0,
        country: String = Storefront.current
    ) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = [
            URLQueryItem(name: "action", value: "search"),
            URLQueryItem(name: "store", value: "itunes"),
            URLQueryItem(name: "country", value: country),
            // "all" spans movies and seasons, so most new searches are one
            // request. The narrower values return the same titles in the same
            // order, and fetch the later pages of one kind.
            URLQueryItem(name: "itemType", value: itemType.rawValue),
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "limit", value: String(pageSize)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        return components?.url
    }

    static func search(query: String, itemType: ItemType = .all, offset: Int = 0) async throws -> Page {
        guard let url = searchURL(query: query, itemType: itemType, offset: offset) else {
            throw URLError(.badURL)
        }
        let request = URLRequest(url: url, timeoutInterval: TitleSearch.timeout)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw status == 429 ? Failure.tooManyRequests : Failure.searchFailed
        }
        return try page(from: data)
    }

    /// Decodes a search response into candidates, discarding anything that is
    /// not a film or TV season with a usable store ID.
    static func parse(_ data: Data) throws -> [Candidate] {
        try page(from: data).candidates
    }

    /// The store IDs of the titles in any CheapCharts answer.
    static func storeIDs(in data: Data) throws -> [String] {
        let response = try JSONDecoder().decode(CheapChartsSearchResponse.self, from: data)
        guard response.status == "success" else { throw Failure.searchFailed }
        return response.items.compactMap(\.storeID)
    }

    static func page(from data: Data) throws -> Page {
        let response = try JSONDecoder().decode(CheapChartsSearchResponse.self, from: data)
        guard response.status == "success" else { throw Failure.searchFailed }

        // Counted before anything is discarded: a full page has more behind it
        // even when some of its entries could not be used.
        let counts = Dictionary(grouping: response.items.compactMap { MediaType(cheapChartsMediaType: $0.mediaType) },
                                by: { $0 }).mapValues(\.count)
        return Page(candidates: response.items.compactMap(Candidate.init(item:)),
                    more: Set(counts.filter { $0.value >= pageSize }.keys))
    }
}

// MARK: - Wire format

/// Search returns a flat `results` array, while the other CheapCharts endpoints
/// nest arrays under keys like `results.buymovies`. Both shapes are accepted so
/// a change in the response envelope degrades to fewer results rather than a
/// thrown error mid-search.
nonisolated struct CheapChartsSearchResponse: Decodable {
    let status: String
    let items: [CheapChartsItem]

    private enum CodingKeys: String, CodingKey { case status, results }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "error"

        if let flat = try? c.decode([CheapChartsItem].self, forKey: .results) {
            items = flat
        } else if let nested = try? c.decode([String: [CheapChartsItem]].self, forKey: .results) {
            items = nested.values.flatMap { $0 }
        } else {
            items = []
        }
    }
}

nonisolated struct CheapChartsItem: Decodable {
    let title: String?
    let mediaType: String?
    let releaseYear: String?
    let idInStore: String?
    let productPageURL: String?

    private enum CodingKeys: String, CodingKey {
        case title, mediaType, releaseYear
        case idInStore
        case productPageURL = "cheapChartsProductPageUrl"
    }

    /// The store ID arrives in `idInStore` on every response observed, but that
    /// field is absent from the published field table, so the product page URL
    /// — which is documented, and ends in the same ID — is used as a fallback.
    var storeID: String? {
        if let direct = idInStore, !direct.isEmpty { return direct }
        guard let url = productPageURL,
              let last = url.split(separator: "?").first?.split(separator: "/").last,
              last.allSatisfy(\.isNumber), !last.isEmpty
        else { return nil }
        return String(last)
    }
}

private extension CheapChartsService.Candidate {
    /// Fails for anything that is not purchasable video: search with
    /// `itemType=all` also returns ebooks, audiobooks and albums.
    nonisolated init?(item: CheapChartsItem) {
        guard let storeID = item.storeID,
              let title = item.title, !title.isEmpty,
              let type = MediaType(cheapChartsMediaType: item.mediaType)
        else { return nil }

        self.storeID = storeID
        self.title = title
        self.year = item.releaseYear.flatMap(Int.init)
        self.type = type
    }
}

private extension MediaType {
    nonisolated init?(cheapChartsMediaType raw: String?) {
        switch raw {
        case "movies": self = .film
        case "seasons": self = .series
        default: return nil
        }
    }
}
