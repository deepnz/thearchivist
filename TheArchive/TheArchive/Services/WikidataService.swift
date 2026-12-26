import Foundation

/// Who made a film, who is in it, which series it belongs to and what it won.
///
/// Apple names a film's director and nobody else. Wikidata knows the rest, is
/// free for any use (CC0), needs no key, and lists the iTunes IDs of films,
/// which is how a missing one leads to its page in the store.
enum WikidataService {

    private static let base = "https://query.wikidata.org/sparql"

    /// Films to a request.
    static let batchSize = 25

    /// The cast kept for a film. Wikidata has no billing order, so they are the
    /// ones with the most Wikipedia articles.
    static let castSize = 8

    nonisolated struct People: Equatable {
        let imdbID: String
        var directors: [NamedLink] = []
        var cast: [NamedLink] = []
        var series: [NamedLink] = []
        var oscars = 0
    }

    // MARK: - Asking

    static func people(imdbIDs: [String]) async throws -> [People] {
        try parsePeople(await answer(to: peopleQuery(imdbIDs: imdbIDs)))
    }

    static func set(_ kind: CollectionSet.Kind, name: String, now: Date) async throws -> CollectionSet? {
        guard let query = membersQuery(kind) else { return nil }
        let members = try parseMembers(await answer(to: query), now: now)
        return CollectionSet(kind: kind, name: name, members: members, checked: now)
    }

    static func request(for query: String) -> URLRequest? {
        guard let url = URL(string: base) else { return nil }
        // Posted: the queries are too long for an address.
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/sparql-query", forHTTPHeaderField: "Content-Type")
        request.setValue("application/sparql-results+json", forHTTPHeaderField: "Accept")
        // Wikidata refuses clients that do not say what they are.
        request.setValue("TheArchivist/1.0 (tvOS app)", forHTTPHeaderField: "User-Agent")
        request.httpBody = Data(query.utf8)
        return request
    }

    private static func answer(to query: String) async throws -> Data {
        guard let request = request(for: query) else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    // MARK: - Queries

    /// Only what an ID can hold gets into a query.
    private static func clean(_ id: String) -> String { id.filter { $0.isASCII && ($0.isLetter || $0.isNumber) } }

    static func peopleQuery(imdbIDs: [String]) -> String {
        let ids = imdbIDs.map { "\"\(clean($0))\"" }.joined(separator: " ")
        // Names that are the same in every language are filed under "mul".
        //
        // The steps are taken as written. Left to choose its own order, Wikidata
        // starts from every person with a name and runs out of time.
        return """
        SELECT DISTINCT ?imdb ?kind ?x ?name ?fame WHERE {
          hint:Query hint:optimizer "None".
          VALUES ?imdb { \(ids) }
          ?film wdt:P345 ?imdb.
          VALUES (?p ?kind) { (wdt:P57 "director") (wdt:P161 "cast") (wdt:P179 "series") (wdt:P166 "oscar") }
          ?film ?p ?x.
          ?x rdfs:label ?name; wikibase:sitelinks ?fame.
          FILTER(LANG(?name) IN ("en", "mul"))
          FILTER(?kind != "oscar" || STRSTARTS(?name, "Academy Award"))
          FILTER(?kind != "series" || EXISTS { ?x wdt:P31/wdt:P279* wd:Q24856 })
        }
        """
    }

    /// The films of a set, with an iTunes ID for every country that has one.
    /// Nil for a TV show, whose seasons come from the store.
    static func membersQuery(_ kind: CollectionSet.Kind) -> String? {
        let isMember: String
        switch kind {
        case .series(let id): isMember = "?film wdt:P179 wd:\(clean(id))."
        case .person(let id):
            // Only films that were ever in the store. A career on record can
            // run to hundreds of shorts and cameos.
            isMember = "{ ?film wdt:P57 wd:\(clean(id)) } UNION { ?film wdt:P161 wd:\(clean(id)) } ?film wdt:P6398 []."
        case .bestPicture: isMember = "?film wdt:P166 wd:Q102427."
        case .show: return nil
        }
        return """
        SELECT ?film (SAMPLE(?label) AS ?name) (MIN(YEAR(?date)) AS ?year) (SAMPLE(?imdb) AS ?imdbID) \
        (GROUP_CONCAT(DISTINCT ?store; separator=",") AS ?stores) (MAX(?links) AS ?fame) WHERE {
          hint:Query hint:optimizer "None".
          \(isMember)
          ?film wikibase:sitelinks ?links; rdfs:label ?label.
          FILTER(LANG(?label) IN ("en", "mul"))
          FILTER EXISTS { ?film wdt:P31/wdt:P279* wd:Q11424 }
          OPTIONAL { ?film wdt:P577 ?date }
          OPTIONAL { ?film wdt:P345 ?imdb }
          OPTIONAL { ?film wdt:P6398 ?store }
        } GROUP BY ?film ORDER BY DESC(?fame) LIMIT 120
        """
    }

    // MARK: - Reading the answers

    nonisolated private struct Answer: Decodable {
        struct Value: Decodable { let value: String }
        struct Results: Decodable { let bindings: [[String: Value]] }
        let results: Results

        var rows: [[String: String]] { results.bindings.map { $0.mapValues(\.value) } }
    }

    /// "Q42" of "http://www.wikidata.org/entity/Q42".
    nonisolated private static func entity(_ address: String?) -> String? {
        address?.split(separator: "/").last.map(String.init)
    }

    static func parsePeople(_ data: Data) throws -> [People] {
        struct Row { let link: NamedLink; let fame: Int }
        var found: [String: [String: [Row]]] = [:]
        for row in try JSONDecoder().decode(Answer.self, from: data).rows {
            guard let imdb = row["imdb"], let kind = row["kind"], let id = entity(row["x"]), let name = row["name"],
                  // A name can come twice, in English and for every language.
                  found[imdb]?[kind]?.contains(where: { $0.link.id == id }) != true else { continue }
            let entry = Row(link: NamedLink(id: id, name: name), fame: row["fame"].flatMap(Int.init) ?? 0)
            found[imdb, default: [:]][kind, default: []].append(entry)
        }
        return found.map { imdb, kinds in
            func links(_ kind: String) -> [NamedLink] {
                (kinds[kind] ?? []).sorted { ($1.fame, $0.link.name) < ($0.fame, $1.link.name) }.map(\.link)
            }
            return People(imdbID: imdb, directors: links("director"), cast: Array(links("cast").prefix(castSize)),
                          series: links("series"), oscars: kinds["oscar"]?.count ?? 0)
        }
    }

    /// The films of a set, oldest first, without those still to come.
    static func parseMembers(_ data: Data, now: Date) throws -> [CollectionSet.Member] {
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: now)
        return try JSONDecoder().decode(Answer.self, from: data).rows.compactMap { row in
            guard let name = row["name"], let year = row["year"].flatMap(Int.init), year <= thisYear else { return nil }
            let stores = (row["stores"] ?? "").split(separator: ",").map(String.init).filter { $0.allSatisfy(\.isNumber) }
            return CollectionSet.Member(title: name, year: year, storeIDs: stores, imdbID: row["imdbID"])
        }
        .sorted { ($0.year, $0.title) < ($1.year, $1.title) }
    }
}
