import Foundation

/// Temporary: canned search results for the walk, copied into the app by
/// tvos-preview.yml. "-live" on the command line uses the real services.
extension TitleSearch {
    static var preview: TitleSearch {
        if ProcessInfo.processInfo.arguments.contains("-live") { return .timedLive }
        return TitleSearch(
            find: { query, kind, offset in
                try await Task.sleep(for: .milliseconds(700))
                print("SAMPLE search \(query) \(kind.rawValue)+\(offset)")
                switch query.lowercased() {
                case "offline": throw URLError(.notConnectedToInternet)
                case "busy": throw CheapChartsService.Failure.tooManyRequests
                case "down": throw CheapChartsService.Failure.searchFailed
                case let q where q.hasPrefix("zz"): return .init(candidates: [], more: [])
                default: break
                }
                let films = Self.films.enumerated().map { ("90\($0)", $1) }
                let shows = Self.shows.enumerated().map { ("80\($0)", $1) }
                func page(_ titles: [(String, (String, Int))], _ type: MediaType) -> [CheapChartsService.Candidate] {
                    titles.dropFirst(offset).prefix(20).map {
                        .init(storeID: $0.0, title: $0.1.0, year: $0.1.1, type: type)
                    }
                }
                let foundFilms = kind == .seasons ? [] : page(films, .film)
                let foundShows = kind == .movies ? [] : page(shows, .series)
                var more: Set<MediaType> = []
                if foundFilms.count == 20 { more.insert(.film) }
                if foundShows.count == 20 { more.insert(.series) }
                return .init(candidates: foundFilms + foundShows, more: more)
            },
            lookUp: { ids in
                try await Task.sleep(for: .milliseconds(300))
                return ids.compactMap { id in
                    let isFilm = id.hasPrefix("90")
                    // The library's own titles are numbered from 1.
                    let isStored = !isFilm && !id.hasPrefix("80")
                    guard let i = Int(id.dropFirst(2)) ?? (isStored ? 0 : nil) else { return nil }
                    let (title, year) = isStored ? ("", 0) : isFilm ? films[i] : shows[i]
                    var result = iTunesResult(id: id, title: title, year: year, type: isFilm ? .film : .series,
                                              artworkURL: "", genre: isFilm ? "Action & Adventure" : "Animation")
                    result.synopsis = "Gotham’s dark knight takes on the city’s worst, and finds that the line between justice and revenge is thinner than the cape he wears. With an unlikely ally and a car that can outrun anything on the road, he has one night to stop a plan that has been years in the making, before the lights go out for good and the city belongs to someone else."
                    // Too long for the page, to see where it is cut off.
                    if title == "Batman Forever" {
                        result.synopsis! += " Two-Face wants revenge, the Riddler wants every thought in Gotham, and a circus acrobat with nothing left to lose wants a place in the cave. A doctor who has read all about split personalities finds one at her window. Between them they turn a quiet night into the longest of the year, with a bank vault in the sky, a party that nobody was invited to, and an island that hides more than its owner lets on. By the time the signal lights up the clouds again, he has to choose which of his two lives he can bear to lose, and whether there is room in either for somebody else."
                    }
                    result.rating = isFilm ? "PG-13" : isStored ? "NR" : "TV-PG"
                    if isFilm || isStored { result.minutes = 126 } else { result.episodes = 13 }
                    return result
                }
            })
    }

    /// The real services, with a line in the system's log for each request.
    private static var timedLive: TitleSearch {
        func timed<T>(_ what: String, _ work: () async throws -> T) async throws -> T {
            let start = Date()
            NSLog("REQ start %@", what)
            do {
                let answer = try await work()
                NSLog("REQ done  %@ after %.2f s", what, -start.timeIntervalSinceNow)
                return answer
            } catch {
                NSLog("REQ ERROR %@ after %.2f s: %@", what, -start.timeIntervalSinceNow, String(describing: error))
                throw error
            }
        }
        return TitleSearch(
            find: { query, kind, offset in
                try await timed("find \(query) \(kind.rawValue)+\(offset)") {
                    try await TitleSearch.live.find(query, kind, offset)
                }
            },
            lookUp: { ids in
                try await timed("look up \(ids.count)") { try await TitleSearch.live.lookUp(ids) }
            })
    }

    nonisolated private static let films: [(String, Int)] = [
        ("Batman", 1989), ("The Batman", 2022), ("Batman Returns", 1992), ("Batman Forever", 1995),
        ("Batman & Robin", 1997), ("Batman Begins", 2005), ("Batman: Mask of the Phantasm", 1993),
        ("Batman v Superman: Dawn of Justice (Ultimate Edition)", 2016), ("The Lego Batman Movie", 2017),
        ("Batman Beyond: Return of the Joker", 2000), ("Batman: The Killing Joke", 2016), ("Batman: Year One", 2011),
        ("Batman Ninja", 2018), ("Batman: Hush", 2019), ("Batman: Gotham by Gaslight", 2018),
        ("Batman: Under the Red Hood", 2010), ("Batman: Assault on Arkham", 2014), ("Batman and Harley Quinn", 2017),
        ("Batman: Soul of the Dragon", 2021), ("Batman 4 Film Collection", 2014),
    ] + (1...25).map { ("Batman: Lost Case \($0)", 1960 + $0) }

    nonisolated private static let shows: [(String, Int)] = [
        ("Batman, Season 3", 1967), ("Batman, Season 1", 1966), ("Batman, Season 2", 1966),
        ("Batman Beyond, Season 1", 1999), ("Batman: The Animated Series, Vol. 1", 1992),
        ("Batman: The Brave and the Bold, Season 1", 2008), ("Batman, The Complete Series", 2014),
    ]
}
