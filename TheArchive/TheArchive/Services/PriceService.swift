import Foundation

/// Prices past and present, and which titles come in 4K.
///
/// CheapCharts watches the store, so it knows what Apple does not say: when a
/// film went 4K, and the lowest it has ever cost. Apple supplies today's price,
/// forty titles to a request; this takes five.
///
/// The service is free for private, non-commercial use, and its data may not be
/// published: https://www.cheapcharts.com/llms.txt.
enum PriceService {

    private static let base = "https://public-api.cheapcharts.com/v1/"

    /// The most titles in one request.
    static let batchSize = 5

    nonisolated struct Details: Equatable {
        let storeID: String
        var has4K = false
        var turned4K: String? = nil
        var hasAtmos = false
        var hdr: String? = nil
        var imdbID: String? = nil
        var imdbRating: Double? = nil
        var tomatoes: Int? = nil
        var isBundle = false
    }

    nonisolated struct History: Equatable {
        let storeID: String
        let points: [PricePoint]
        let lowest: PricePoint?

        var highest: Double? { points.map(\.price).max() }
    }

    static func detailsURL(ids: [String], type: MediaType, country: String = Storefront.current) -> URL? {
        url("Prices.php", ["action": "getPrices", "idInStore": ids.joined(separator: ",")], type, country)
    }

    static func historyURL(ids: [String], type: MediaType, country: String = Storefront.current) -> URL? {
        // 4K is sold at the HD price.
        url("Prices.php", ["action": "getPriceHistory", "idInStore": ids.joined(separator: ","), "quality": "hd"],
            type, country)
    }

    static func lowsURL(type: MediaType, country: String = Storefront.current) -> URL? {
        url("Deals.php", ["action": "getDeals", "onlyLowest": "1", "sort": "popularity", "limit": "40"], type, country)
    }

    private static func url(_ page: String, _ query: [String: String], _ type: MediaType, _ country: String) -> URL? {
        var components = URLComponents(string: base + page)
        let common = ["store": "itunes", "country": country, "itemType": type == .film ? "buymovies" : "seasons"]
        components?.queryItems = query.merging(common) { a, _ in a }.sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        return components?.url
    }

    static func details(ids: [String], type: MediaType) async throws -> [Details] {
        try parseDetails(await data(from: detailsURL(ids: ids, type: type)))
    }

    static func history(ids: [String], type: MediaType) async throws -> [History] {
        try parseHistory(await data(from: historyURL(ids: ids, type: type)))
    }

    /// The store IDs of titles that have never been cheaper than today.
    static func lows(type: MediaType) async throws -> [String] {
        try CheapChartsService.storeIDs(in: await data(from: lowsURL(type: type)))
    }

    private static func data(from url: URL?) async throws -> Data {
        guard let url else { throw URLError(.badURL) }
        let request = URLRequest(url: url, timeoutInterval: TitleSearch.timeout)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw status == 429 ? CheapChartsService.Failure.tooManyRequests : CheapChartsService.Failure.searchFailed
        }
        return data
    }

    // MARK: - Reading the answers

    static func parseDetails(_ data: Data) throws -> [Details] {
        try records(in: data).map { record, id in
            Details(storeID: id,
                    has4K: record.flag("has4K"),
                    turned4K: record.text("turned4K"),
                    hasAtmos: record.flag("hasAtmos"),
                    hdr: record.text("hdrFormat").flatMap { $0 == "No HDR" ? nil : $0 },
                    imdbID: record.text("imdbId").flatMap { $0.hasPrefix("tt") ? $0 : nil },
                    imdbRating: record.number("imdbRating").flatMap { $0 > 0 ? $0 : nil },
                    tomatoes: record.number("rottenTomatoesRating").flatMap { $0 > 0 ? Int($0) : nil },
                    isBundle: record.flag("isMovieBundle") || record.flag("isBundle"))
        }
    }

    static func parseHistory(_ data: Data) throws -> [History] {
        func point(_ value: Any?) -> PricePoint? {
            guard let record = value as? [String: Any], let date = record.text("date"),
                  let price = record.number("price"), price > 0 else { return nil }
            return PricePoint(date: date, price: price)
        }
        return try records(in: data).map { record, id in
            let points = (record["price_history"] as? [Any] ?? []).compactMap(point)
            return History(storeID: id, points: points,
                           lowest: point(record["lowest_price"]) ?? points.min { $0.price < $1.price })
        }
    }

    /// The titles in an answer, with their store IDs.
    ///
    /// Read by hand, since a flag comes as true, as 1 and as "1", depending on
    /// the title, and one that does not decode must not cost the others.
    private static func records(in data: Data) throws -> [([String: Any], String)] {
        guard let answer = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              answer["status"] as? String == "success" else { throw CheapChartsService.Failure.searchFailed }
        let lists = (answer["results"] as? [String: Any] ?? [:]).values.compactMap { $0 as? [[String: Any]] }
        return lists.joined().compactMap { record in
            guard !record.flag("not_found"), let id = record.text("idInStore") else { return nil }
            return (record, id)
        }
    }
}

private nonisolated extension [String: Any] {
    func text(_ key: String) -> String? {
        switch self[key] {
        case let text as String: return text.isEmpty ? nil : text
        case let number as Int: return String(number)
        default: return nil
        }
    }

    func number(_ key: String) -> Double? {
        switch self[key] {
        case let number as Double: return number
        case let number as Int: return Double(number)
        case let text as String: return Double(text)
        default: return nil
        }
    }

    func flag(_ key: String) -> Bool {
        if let flag = self[key] as? Bool { return flag }
        return number(key) == 1 || (self[key] as? String)?.lowercased() == "true"
    }
}
