import Foundation

/// Temporary: for the walk. Titles come from Apple and people from Wikidata, for
/// real. Prices past and formats are made up, and the real service is only
/// checked for answers that can be read.
extension FactSources {
    static var preview: FactSources {
        let imdb = ["960891136": "tt0816692", "1520266716": "tt0119217", "300913833": "tt0112697", "311726400": "tt0120382",
                    "218725367": "tt0099653", "286147467": "tt0177789", "267656434": "tt0101272", "315584649": "tt0105793",
                    "286041794": "tt0114694", "303609201": "tt0107211", "1520286508": "tt0160862"]
        func log(_ line: String) {
            guard let file = fopen("/tmp/req.log", "a") else { return }
            fputs(line + "\n", file); fclose(file)
        }
        func check<T>(_ what: String, _ count: (T) -> String, _ work: () async throws -> T) async throws -> T {
            do {
                let answer = try await work()
                log("REQ ok \(what): \(count(answer))")
                return answer
            } catch {
                log("REQ ERROR \(what): \(String(describing: error).prefix(300))")
                throw error
            }
        }
        return FactSources(
            store: { ids in try await check("store \(ids.count)", { "\($0.count), priced \($0.filter { $0.price != nil }.count)" }) { try await FactSources.live.store(ids) } },
            seasons: { id in try await check("seasons", { "\($0.count)" }) { try await FactSources.live.seasons(id) } },
            details: { ids, type in
                _ = try? await check("details \(ids.count) \(type)", { "\($0.count), with IMDb \($0.filter { $0.imdbID != nil }.count), 4K \($0.filter(\.has4K).count), dated \($0.filter { $0.turned4K != nil }.count)" }) {
                    try await FactSources.live.details(ids, type)
                }
                return ids.map { id in
                    let is4K = (Int(id) ?? 0) % 3 != 0
                    return .init(storeID: id, has4K: is4K, turned4K: is4K ? "2024-05-14" : nil, hasAtmos: is4K,
                                 hdr: is4K ? "Dolby Vision" : nil, imdbID: imdb[id], imdbRating: 7.9, tomatoes: 88)
                }
            },
            history: { ids, type in
                _ = try? await check("history \(ids.count) \(type)", { "\($0.count), points \($0.map { $0.points.count > 1 })" }) {
                    try await FactSources.live.history(ids, type)
                }
                let points: [PricePoint] = [("2017-01-10", 19.99), ("2018-03-06", 14.99), ("2019-11-26", 7.99), ("2019-12-10", 14.99),
                    ("2021-06-01", 9.99), ("2021-06-22", 14.99), ("2023-02-14", 4.99), ("2023-02-28", 14.99), ("2025-09-02", 9.99)]
                    .map { PricePoint(date: $0.0, price: $0.1) }
                return ids.map { .init(storeID: $0, points: points, lowest: PricePoint(date: "2023-02-14", price: 4.99)) }
            },
            lows: { type in
                _ = try? await check("lows", { "\($0.count)" }) { try await FactSources.live.lows(type) }
                return Array(imdb.keys)
            },
            people: { ids in try await check("people \(ids.count)", { "\($0.count), cast \($0.map(\.cast.count)), series \($0.flatMap(\.series).map(\.name)), oscars \($0.map(\.oscars))" }) { try await FactSources.live.people(ids) } },
            set: { kind, name, now in try await check("set \(name)", { "\($0?.members.count ?? -1), in a store \($0?.members.filter { !$0.storeIDs.isEmpty }.count ?? -1)" }) { try await FactSources.live.set(kind, name, now) } }
        )
    }
}
