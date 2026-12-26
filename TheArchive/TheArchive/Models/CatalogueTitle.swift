import Foundation

/// What a search result and a title in the library have in common, and how
/// both are written out on screen.
nonisolated protocol CatalogueTitle {
    var title: String { get }
    var year: Int { get }
    var type: MediaType { get }
    var artworkURL: String { get }
}

nonisolated extension CatalogueTitle {

    /// Year as a bare 4-digit string, for use in `Text`.
    ///
    /// A string containing interpolation binds to `Text`'s `LocalizedStringKey`
    /// overload, which formats interpolated numbers with locale grouping and
    /// renders 1954 as "1,954". Converting to String first selects the
    /// `Text(String)` overload, which does no formatting. The same applies to a
    /// ternary of such strings, so both shapes need this.
    var yearText: String { String(year) }

    /// The name to lead with: a film's title, or the show a season belongs to.
    var name: String { SeasonTitle(title, type: type).show }

    /// Which season it is, such as "Season 3", when the store title says so.
    var season: String? { SeasonTitle(title, type: type).season }

    /// One line under a poster: "FILM · 1957", or "SEASON 3 · 1967". A season
    /// with a longer name, such as "The Complete Series", takes the line to
    /// itself, since a card has no room for more.
    var metadata: String {
        var kind = season ?? (type == .film ? "Film" : "TV Show")
        if kind.hasPrefix("The ") { kind.removeFirst(4) }
        // The store has no date for a few titles, which decode as year 0.
        let hasRoom = year > 0 && kind.count <= "Season 10".count
        return (hasRoom ? "\(kind) · \(yearText)" : kind).uppercased()
    }

    /// The same facts as a sentence, for VoiceOver.
    var spokenDescription: String {
        let kind = type == .film ? "Film" : "TV show"
        return "\(kind): \(title)" + (year > 0 ? ", \(yearText)" : "")
    }
}

/// A season's store title, taken apart: "Batman Beyond, Season 3" is season 3
/// of Batman Beyond.
///
/// Seasons are sold as separate titles, and the number sits at the end, where a
/// long show name pushes it out of sight on a poster card.
nonisolated struct SeasonTitle: Equatable {
    let show: String
    let season: String?

    /// Its place in the show, for putting seasons in order. A part counts too:
    /// "Season 4, Pt. 2" comes after "Season 4, Pt. 1".
    let order: Double?

    init(_ title: String, type: MediaType) {
        // "Season 3" needs no comma before it. The other words do, or "World
        // Series 2016" would lose half its name.
        let pattern = #"(?i)(?:(?:[,:]|\s+[-–])\s+(?:(?:season|staffel|saison|stagione|temporada|series|vol\.?|volume|book)\s+\d+|the complete (?:series|collection))|\s+(?:season|staffel|saison|stagione|temporada)\s+\d+).*$"#
        guard type == .series,
              let range = title.range(of: pattern, options: .regularExpression),
              range.lowerBound > title.startIndex
        else {
            show = title
            season = nil
            order = nil
            return
        }
        show = String(title[..<range.lowerBound])
        let tail = title[range].drop { !$0.isLetter }
        season = String(tail)

        let numbers = tail.split { !$0.isNumber }.compactMap { Double($0) }
        order = numbers.first.map { $0 + min(numbers.dropFirst().first ?? 0, 999) / 1_000 }
    }
}
