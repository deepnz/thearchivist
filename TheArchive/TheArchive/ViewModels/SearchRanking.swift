import Foundation

/// Puts search results in the order someone looking for a title expects.
///
/// CheapCharts matches on individual words, so "batman beyond" also returns
/// "Beyond Paradise" and "Beyond the Bolex". Ranking rather than filtering
/// keeps the loose matches reachable — a search for a half-remembered title
/// should still show something — while putting exact matches at the top.
nonisolated enum SearchRanking {

    /// How well a title matches what was typed, best first.
    enum Match: Int, Comparable {
        case exact
        /// The same but for a leading "The", "A" or "An".
        case exactWithoutArticle
        /// Starts with the text, up to the end of a word: "Up in the Air" for "up".
        case startsWithWords
        /// Starts with the text partway through a word, as half-typed text does.
        case startsWith
        case contains
        /// Shares a word or two with the text.
        case loose

        static func < (lhs: Match, rhs: Match) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Titles in ranked order, with the seasons of a show kept together and in
    /// number order. CheapCharts returns season 3 of a show ahead of season 1.
    static func rank(
        _ candidates: [CheapChartsService.Candidate],
        for query: String
    ) -> [CheapChartsService.Candidate] {
        let query = Key(query)

        struct Entry {
            let candidate: CheapChartsService.Candidate
            let match: Match
            let season: Double?
            /// Where the show first appears in the service's own order.
            let group: Int
            let offset: Int
        }

        var firstOffset: [String: Int] = [:]
        let entries = candidates.enumerated().map { offset, candidate -> Entry in
            let parts = SeasonTitle(candidate.title, type: candidate.type)
            let key = Key(parts.show)
            // A film groups only with itself: two films can share a name.
            let groupName = candidate.type == .series ? key.text : candidate.storeID
            let group = firstOffset[groupName] ?? offset
            firstOffset[groupName] = group
            return Entry(candidate: candidate, match: match(key, query),
                         season: parts.order, group: group, offset: offset)
        }

        return entries.sorted { lhs, rhs in
            if lhs.match != rhs.match { return lhs.match < rhs.match }
            if lhs.group != rhs.group { return lhs.group < rhs.group }
            // A complete-series set has no number and follows the seasons.
            let (left, right) = (lhs.season ?? .infinity, rhs.season ?? .infinity)
            if left != right { return left < right }
            return lhs.offset < rhs.offset
        }
        .map(\.candidate)
    }

    /// How well a title matches the text. A season is judged by its show's
    /// name, so "the office" is an exact match for "The Office, Season 1".
    static func match(_ candidate: CheapChartsService.Candidate, _ query: String) -> Match {
        match(Key(SeasonTitle(candidate.title, type: candidate.type).show), Key(query))
    }

    private static func match(_ title: Key, _ query: Key) -> Match {
        if title.text == query.text { return .exact }
        if title.withoutArticle == query.withoutArticle { return .exactWithoutArticle }
        for (name, wordEnds) in [(title.text, title.wordEnds),
                                 (title.withoutArticle, title.wordEndsWithoutArticle)] {
            for text in [query.text, query.withoutArticle] where name.hasPrefix(text) {
                return wordEnds.contains(text.count) ? .startsWithWords : .startsWith
            }
        }
        return title.text.contains(query.withoutArticle) ? .contains : .loose
    }

    /// A name reduced to what matters for comparing: letters and digits, with
    /// no case, accents or punctuation. "Spider-Man" is "spiderman".
    private struct Key {
        let text: String
        let withoutArticle: String
        /// How many letters in each word ends.
        let wordEnds: Set<Int>
        let wordEndsWithoutArticle: Set<Int>

        init(_ name: String) {
            let words = name
                .replacingOccurrences(of: "&", with: " and ")
                .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
                .split { !$0.isLetter && !$0.isNumber }
                .map(String.init)
            // "The" by itself is a title, or the start of one.
            let hasArticle = words.count > 1 && ["the", "a", "an"].contains(words[0])
            let rest = hasArticle ? Array(words.dropFirst()) : words
            text = words.joined()
            withoutArticle = rest.joined()
            wordEnds = Self.ends(of: words)
            wordEndsWithoutArticle = Self.ends(of: rest)
        }

        private static func ends(of words: [String]) -> Set<Int> {
            var length = 0
            return Set(words.map { word in
                length += word.count
                return length
            })
        }
    }
}
