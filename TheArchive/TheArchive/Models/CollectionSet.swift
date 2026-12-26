import Foundation

/// Titles that belong together: the films of a series, the seasons of a show,
/// someone's work, or the winners of an award.
nonisolated struct CollectionSet: Codable, Equatable, Identifiable {

    enum Kind: Codable, Equatable, Hashable {
        /// A film series, by its Wikidata ID.
        case series(String)
        /// A TV show, by its Apple ID.
        case show(String)
        /// Someone's films, by their Wikidata ID.
        case person(String)
        case bestPicture

        var id: String {
            switch self {
            case .series(let id): return "series:\(id)"
            case .show(let id):   return "show:\(id)"
            case .person(let id): return "person:\(id)"
            case .bestPicture:    return "best-picture"
            }
        }
    }

    struct Member: Codable, Equatable, Identifiable {
        let title: String
        let year: Int
        /// Its iTunes IDs. Wikidata has one for each country a film is sold in.
        let storeIDs: [String]
        var imdbID: String? = nil
        /// Which season it is.
        var season: Double? = nil

        var id: String { imdbID ?? storeIDs.first ?? title }
    }

    let kind: Kind
    let name: String
    let members: [Member]
    var checked: Date

    var id: String { kind.id }
}

/// How much of a set someone has.
nonisolated struct SetProgress: Equatable, Identifiable {
    let set: CollectionSet
    /// The library's copy of each member, by the member's ID.
    let items: [String: LibraryItem]

    var id: String { self.set.id }

    /// The members that can be had: those in the library, and those that have
    /// been in some country's store.
    var members: [CollectionSet.Member] {
        self.set.members.filter { items[$0.id] != nil || !$0.storeIDs.isEmpty }
    }
    /// Members owned, rather than wanted.
    var owned: Int { members.filter { !isMissing($0) }.count }
    var total: Int { members.count }
    var isComplete: Bool { owned == total }
    var missing: [CollectionSet.Member] { members.filter(isMissing) }

    func isMissing(_ member: CollectionSet.Member) -> Bool { items[member.id]?.holding.isWanted != false }

    init(_ set: CollectionSet, library: [LibraryItem], facts: [String: TitleFacts]) {
        self.set = set
        var items: [String: LibraryItem] = [:]
        if case .show = set.kind {
            // Shows are matched by season, as the store sells some twice.
            let owned = library.filter { item in
                item.type == .series && set.kind == facts[item.iTunesID]?.showID.map(CollectionSet.Kind.show)
            }
            let whole = owned.first { SeasonTitle($0.title, type: .series).order == nil }
            for member in set.members {
                items[member.id] = owned.first { member.storeIDs.contains($0.iTunesID) }
                    ?? owned.first { Self.covers($0, member) } ?? whole
            }
        } else {
            let byStoreID = Dictionary(library.map { ($0.iTunesID, $0) }, uniquingKeysWith: { a, _ in a })
            let byIMDb = Dictionary(library.compactMap { item in
                // A bundle can carry the ID of a film in it.
                facts[item.iTunesID].flatMap { $0.isBundle ? nil : $0.imdbID }.map { ($0, item) }
            }, uniquingKeysWith: { a, b in a.holding.isWanted ? b : a })
            for member in set.members {
                items[member.id] = member.imdbID.flatMap { byIMDb[$0] }
                    ?? member.storeIDs.lazy.compactMap { byStoreID[$0] }.first
            }
        }
        self.items = items
    }

    /// Whether an owned season is the one a member stands for. "Season 4"
    /// covers "Season 4, Pt. 1", and either part counts as having season 4.
    private static func covers(_ item: LibraryItem, _ member: CollectionSet.Member) -> Bool {
        guard let wanted = member.season, let had = SeasonTitle(item.title, type: .series).order else { return false }
        return had == wanted || had == wanted.rounded(.down) || had.rounded(.down) == wanted
    }
}

nonisolated extension CollectionSet {

    /// The seasons of a show, from everything the store sells of it.
    ///
    /// The store lists a season again in another language, as a deluxe edition
    /// and inside the complete series, so each number is kept once.
    static func show(id: String, seasons: [iTunesResult], now: Date) -> CollectionSet? {
        var byNumber: [Double: (title: iTunesResult, name: String)] = [:]
        for title in seasons {
            let parts = SeasonTitle(title.title, type: .series)
            guard let order = parts.order, order < 100 else { continue }
            // The plainest title of a season is the ordinary edition.
            if let known = byNumber[order], known.title.title.count <= title.title.count { continue }
            byNumber[order] = (title, parts.show)
        }
        // A season sold whole and in parts is one season.
        for order in byNumber.keys where order != order.rounded(.down) {
            if byNumber[order.rounded(.down)] != nil { byNumber[order] = nil }
        }
        guard byNumber.count > 1, let name = byNumber.min(by: { $0.key < $1.key })?.value.name else { return nil }
        let members = byNumber.sorted { $0.key < $1.key }.map { order, season in
            Member(title: season.title.title, year: season.title.year, storeIDs: [season.title.id], season: order)
        }
        return CollectionSet(kind: .show(id), name: name, members: members, checked: now)
    }

    /// What the missing titles of a set would cost.
    struct Quote: Equatable {
        /// One by one.
        let singly: Double
        let count: Int
        /// A bundle with several of them in it, if it costs less than they do.
        let bundle: FilmBundle?
        let saving: Double
    }

    /// Prices the missing titles, and looks for a bundle that beats them.
    static func quote(for missing: [iTunesResult]) -> Quote? {
        let priced = missing.filter { $0.price != nil }
        guard !priced.isEmpty else { return nil }
        let total = priced.compactMap(\.price).reduce(0, +)
        var best: (bundle: FilmBundle, saving: Double)? = nil
        for (bundle, titles) in Dictionary(grouping: priced.filter { $0.bundle != nil }, by: { $0.bundle! }) {
            guard titles.count > 1, let price = bundle.price else { continue }
            let saving = titles.compactMap(\.price).reduce(0, +) - price
            if saving > 0.005, saving > (best?.saving ?? 0) { best = (bundle, saving) }
        }
        return Quote(singly: total, count: priced.count, bundle: best?.bundle, saving: best?.saving ?? 0)
    }
}
