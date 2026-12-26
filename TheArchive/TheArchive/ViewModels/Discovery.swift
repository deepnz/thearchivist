import Foundation

/// What the Discover page finds in the library.
nonisolated enum Discovery {

    /// Wanted titles down to a price worth buying at, those with a target first,
    /// then the biggest drops.
    static func worthBuying(_ items: [LibraryItem], facts: [String: TitleFacts]) -> [LibraryItem] {
        func drop(_ item: LibraryItem) -> Double {
            guard let facts = facts[item.iTunesID], let price = facts.price, let highest = facts.highest, highest > 0
            else { return 0 }
            return 1 - price / highest
        }
        return items.filter { $0.isWorthBuying(facts[$0.iTunesID]) }.sorted { lhs, rhs in
            let (left, right) = (lhs.holding.targetPrice != nil, rhs.holding.targetPrice != nil)
            return left == right ? drop(lhs) > drop(rhs) : left
        }
    }

    /// Owned titles that went 4K since they were added, the latest first.
    static func gained4K(_ items: [LibraryItem], facts: [String: TitleFacts]) -> [LibraryItem] {
        items.filter { $0.hasGained4K(facts[$0.iTunesID]) }
            .sorted { (facts[$0.iTunesID]?.turned4K ?? "") > (facts[$1.iTunesID]?.turned4K ?? "") }
    }

    /// Owned titles the store no longer has.
    static func gone(_ items: [LibraryItem], facts: [String: TitleFacts]) -> [LibraryItem] {
        items.filter { !$0.holding.isWanted && facts[$0.iTunesID]?.isGone == true }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Something owned and not watched yet, other than what was suggested last.
    static func tonight(_ items: [LibraryItem], facts: [String: TitleFacts], genre: String?,
                        length: LibraryFilter.Length?, except last: String?) -> LibraryItem? {
        let filter = LibraryFilter(watched: .unwatched, length: length)
        let choices = items.filter { item in
            !item.holding.isWanted && filter.matches(item, facts[item.iTunesID])
                && (genre == nil || item.genres.contains(genre!))
        }
        return choices.filter { $0.id != last }.randomElement() ?? choices.first
    }

    /// Someone with several films in the library.
    struct Person: Equatable, Identifiable {
        let link: NamedLink
        let films: Int
        let isDirector: Bool

        var id: String { link.id }
    }

    /// The people behind the owned films, most films first.
    static func people(_ items: [LibraryItem], facts: [String: TitleFacts], limit: Int = 20) -> [Person] {
        var counts: [NamedLink: (all: Int, directed: Int)] = [:]
        for item in items where !item.holding.isWanted {
            guard let facts = facts[item.iTunesID] else { continue }
            for link in Set(facts.directors + facts.cast) { counts[link, default: (0, 0)].all += 1 }
            for link in facts.directors { counts[link, default: (0, 0)].directed += 1 }
        }
        return counts.filter { $0.value.all > 1 }
            .map { Person(link: $0.key, films: $0.value.all, isDirector: $0.value.directed * 2 >= $0.value.all) }
            .sorted { ($1.films, $0.link.name) < ($0.films, $1.link.name) }
            .prefix(limit).map { $0 }
    }

    /// Titles in the library that go by a name: their own, or that of someone
    /// who made or is in them.
    static func matches(_ query: String, in items: [LibraryItem], facts: [String: TitleFacts]) -> [LibraryItem] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard query.count > 1 else { return [] }
        func isMatch(_ name: String) -> Bool {
            // From the start of a word: "ford" is not in "Clifford".
            name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]).map { range in
                range.lowerBound == name.startIndex || !name[name.index(before: range.lowerBound)].isLetter
            } ?? false
        }
        let titles = items.filter { isMatch($0.title) }
        let people = items.filter { item in
            guard !isMatch(item.title), let facts = facts[item.iTunesID] else { return false }
            return (facts.directors + facts.cast).contains { isMatch($0.name) }
                || (item.type == .film && facts.maker.map(isMatch) == true)
        }
        return LibraryViewModel.sort(titles, by: .az) + LibraryViewModel.sort(people, by: .az)
    }
}

/// The owned part of a library in numbers.
nonisolated struct CollectionStats: Equatable {
    struct Bar: Equatable, Identifiable {
        let name: String
        let count: Int
        var id: String { name }
    }

    var films = 0
    var shows = 0
    var wanted = 0
    var watched = 0
    /// Minutes of film. Seasons do not say how long they run.
    var minutes = 0
    /// What it would cost to buy today, and how many titles that covers.
    var value = 0.0
    var priced = 0
    var paid = 0.0
    var currency = "USD"
    var decades: [Bar] = []
    var genres: [Bar] = []
    var directors: [Bar] = []
    var formats: [Bar] = []
    var oscarWinners = 0

    var total: Int { films + shows }

    init(_ items: [LibraryItem], facts: [String: TitleFacts]) {
        let owned = items.filter { !$0.holding.isWanted }
        wanted = items.count - owned.count
        var decades: [Int: Int] = [:], genres: [String: Int] = [:], directors: [String: Int] = [:]
        var formats: [String: Int] = [:], currencies: [String: Int] = [:]
        for item in owned {
            if item.type == .film { films += 1 } else { shows += 1 }
            if item.watched { watched += 1 }
            paid += item.holding.pricePaid ?? 0
            if let decade = LibraryFilter.decade(of: item.year) { decades[decade, default: 0] += 1 }
            for genre in item.genres { genres[genre, default: 0] += 1 }
            for disc in item.holding.discs { formats["\(disc.title) disc", default: 0] += 1 }
            guard let facts = facts[item.iTunesID] else { continue }
            if let price = facts.price {
                value += price
                priced += 1
            }
            if let currency = facts.currency { currencies[currency, default: 0] += 1 }
            if item.type == .film { minutes += facts.minutes ?? 0 }
            if facts.oscars > 0 { oscarWinners += 1 }
            if facts.has4K { formats["4K", default: 0] += 1 }
            if facts.hdr?.contains("Dolby Vision") == true { formats["Dolby Vision", default: 0] += 1 }
            if facts.hasAtmos { formats["Dolby Atmos", default: 0] += 1 }
            if item.type == .film, !facts.isBundle {
                let names = facts.directors.isEmpty ? [facts.maker].compactMap { $0 } : facts.directors.map(\.name)
                for name in names { directors[name, default: 0] += 1 }
            }
        }
        func top(_ counts: [String: Int], _ limit: Int) -> [Bar] {
            counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(limit).map { Bar(name: $0.key, count: $0.value) }
        }
        currency = top(currencies, 1).first?.name ?? "USD"
        self.decades = decades.sorted { $0.key < $1.key }
            .map { Bar(name: LibraryFilter.name(ofDecade: $0.key), count: $0.value) }
        self.genres = top(genres, 8)
        self.directors = top(directors.filter { $0.value > 1 }, 8)
        self.formats = top(formats, 6)
    }

    func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: currency).precision(.fractionLength(0)))
    }
}
