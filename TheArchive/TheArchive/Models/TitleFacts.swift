import Foundation

/// A price on the day it was set.
nonisolated struct PricePoint: Codable, Equatable {
    /// As the service writes it, such as "2016-07-16".
    let date: String
    let price: Double

    var day: Date? {
        try? Date(date, strategy: .iso8601.year().month().day())
    }
}

/// A set of films sold together.
nonisolated struct FilmBundle: Codable, Equatable, Hashable {
    let id: String
    let name: String
    let price: Double?
}

/// Someone who made or is in a film, or a series it belongs to. The ID is
/// Wikidata's.
nonisolated struct NamedLink: Codable, Equatable, Hashable, Identifiable {
    let id: String
    let name: String
}

/// What the services say about a title: its price, its picture and sound, and
/// who made it.
///
/// Kept on the device and not in iCloud. It can be fetched again at any time,
/// and it is not the collector's own.
nonisolated struct TitleFacts: Codable, Equatable {

    // From Apple.
    var price: Double? = nil
    var currency: String? = nil
    var minutes: Int? = nil
    var rating: String? = nil
    /// A film's director, or the show a season belongs to.
    var maker: String? = nil
    /// The show, as Apple numbers it.
    var showID: String? = nil
    var bundle: FilmBundle? = nil
    /// Whether the store no longer has it.
    var isGone = false

    // From CheapCharts.
    var has4K = false
    /// The day it was first seen in 4K.
    var turned4K: String? = nil
    var hasAtmos = false
    /// "Dolby Vision", "HDR10" and the like.
    var hdr: String? = nil
    var imdbID: String? = nil
    var imdbRating: Double? = nil
    var tomatoes: Int? = nil
    var isBundle = false
    var lowest: PricePoint? = nil
    var highest: Double? = nil

    // From Wikidata.
    var directors: [NamedLink] = []
    var cast: [NamedLink] = []
    var series: [NamedLink] = []
    var oscars = 0

    /// When each source was last asked.
    var checked: [Source: Date] = [:]

    enum Source: String, Codable, CodingKeyRepresentable {
        case store, details, history, people
    }

    // MARK: - Prices

    /// The lowest price known, today's included.
    var lowestPrice: Double? {
        [lowest?.price, price].compactMap { $0 }.min()
    }

    /// Whether it has never been cheaper. A title that has only ever had one
    /// price is not at its lowest in any sense that helps.
    var isAtLowest: Bool {
        guard let price, let lowest = lowest?.price, let highest else { return false }
        return price <= lowest && price < highest
    }

    func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: currency ?? "USD"))
    }

    var priceText: String? { price.map(money) }

    // MARK: - Picture and sound

    /// Such as "4K", "Dolby Vision" and "Atmos".
    var formats: [String] {
        var formats: [String] = []
        if has4K { formats.append("4K") }
        if let hdr { formats.append(hdr) }
        if hasAtmos { formats.append("Atmos") }
        return formats
    }

    /// Whether it went 4K after the day given.
    func turned4K(after date: Date) -> Bool {
        guard has4K, let turned4K, let day = PricePoint(date: turned4K, price: 0).day else { return false }
        return day > date
    }
}

nonisolated extension LibraryItem {
    /// Whether a wanted title is down to a price worth buying it at: the target
    /// set for it, or the lowest ever where none is.
    func isWorthBuying(_ facts: TitleFacts?) -> Bool {
        guard holding.isWanted, let facts, let price = facts.price else { return false }
        if let target = holding.targetPrice { return price <= target }
        return facts.isAtLowest
    }

    /// Whether an owned title went 4K after it was added. Apple gives the
    /// better version to everyone who has bought it.
    func hasGained4K(_ facts: TitleFacts?) -> Bool {
        !holding.isWanted && facts?.turned4K(after: dateAdded) == true
    }
}
