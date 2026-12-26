import Foundation

// Nonisolated so the responses can be decoded anywhere: under the target's
// default main-actor isolation their Decodable conformances were usable only
// on the main actor.
nonisolated struct iTunesSearchResponse: Decodable {
    let results: [iTunesResult]

    private enum CodingKeys: String, CodingKey { case results }
    /// Decodes from any record, to step over one that is not a usable title.
    private struct Skipped: Decodable {}

    /// Leaves out a record that cannot be used, rather than losing every other
    /// result in the reply with it.
    init(from decoder: Decoder) throws {
        var records = try decoder.container(keyedBy: CodingKeys.self)
            .nestedUnkeyedContainer(forKey: .results)
        var results: [iTunesResult] = []
        while !records.isAtEnd {
            if let result = try? records.decode(iTunesResult.self) {
                results.append(result)
            } else {
                _ = try records.decode(Skipped.self)
            }
        }
        self.results = results
    }
}

/// A title in Apple's store, as search shows it before it is in the library.
nonisolated struct iTunesResult: CatalogueTitle, Identifiable, Hashable {
    let id: String           // derived from trackId or collectionId
    let title: String
    var year: Int
    let type: MediaType
    let artworkURL: String   // 600x900bb substituted

    /// Apple's own genre for the title, when the record carries one. Offered as
    /// the starting tag on add; the user is free to change it.
    let genre: String?

    // What helps tell two results apart before adding one. Shown on the title
    // page and not stored.
    var synopsis: String? = nil
    /// The age rating, such as "PG-13" or "TV-MA".
    var rating: String? = nil
    /// A film's running time.
    var minutes: Int? = nil
    /// How many episodes a season has.
    var episodes: Int? = nil
    /// Today's price in HD, or in SD where it has no other. Nil when it is not
    /// for sale.
    var price: Double? = nil
    var currency: String? = nil
    /// A film's director, or the show a season belongs to.
    var maker: String? = nil
    /// The show, as Apple numbers it.
    var showID: String? = nil
    /// The set of films it is also sold in.
    var bundle: FilmBundle? = nil
    /// A film's trailer.
    var trailer: URL? = nil

    /// The tags it gets when it is added.
    var tags: [String] { genre.map { Genre.tags(from: [$0]) } ?? [] }

    /// Running time or episode count, such as "2 h 6 min" or "10 episodes".
    var length: String? {
        if let episodes, type == .series {
            return episodes == 1 ? "1 episode" : "\(episodes) episodes"
        }
        guard let minutes, minutes > 0 else { return nil }
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// A description without the markup some records carry, such as
    /// "Emmy&#174;-nominated" and "<i>Malcolm in the Middle</i>".
    static func plain(_ text: String) -> String {
        var plain = text
            .replacing(#/<br ?/?>/#.ignoresCase(), with: "\n")
            .replacing(#/</?[a-zA-Z][^<>]*>/#, with: "")
            .replacing(#/&#([0-9]{1,7});/#) { match in
                UInt32(match.1).flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? ""
            }
        // The ampersand last, or "&amp;lt;" would be read twice.
        for (code, character) in [("&quot;", "\""), ("&apos;", "'"), ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")] {
            plain = plain.replacingOccurrences(of: code, with: character)
        }
        return plain.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The release year, or 0 when the record has no usable date.
    ///
    /// Read from the leading digits rather than by parsing the timestamp. The
    /// parse took the year in the device's time zone, so a release dated
    /// "2000-01-01T00:00:00Z" showed as 1999 anywhere west of Greenwich. The
    /// store writes a calendar date as a UTC timestamp, so the date as written
    /// is the one to keep. It also saves building an ISO8601DateFormatter for
    /// every record decoded.
    static func year(fromReleaseDate date: String) -> Int {
        let digits = date.prefix(4)
        guard digits.count == 4,
              digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let year = Int(digits)
        else { return 0 }
        return year
    }
}

// In an extension, so the struct keeps its memberwise initialiser.
nonisolated extension iTunesResult: Decodable {

    private enum CodingKeys: String, CodingKey {
        case trackId, collectionId, trackName, collectionName
        case releaseDate, wrapperType, kind, collectionType
        case artworkUrl100, primaryGenreName
        case longDescription, shortDescription, contentAdvisoryRating
        case trackTimeMillis, trackCount
        case artistName, artistId, currency, previewUrl
        case trackPrice, trackHdPrice, collectionPrice, collectionHdPrice
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)

        let kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? ""
        let collectionType = try c.decodeIfPresent(String.self, forKey: .collectionType) ?? ""
        let trackId = try c.decodeIfPresent(Int.self, forKey: .trackId)
        let collectionId = try c.decodeIfPresent(Int.self, forKey: .collectionId)
        let trackName = try c.decodeIfPresent(String.self, forKey: .trackName)
        let collectionName = try c.decodeIfPresent(String.self, forKey: .collectionName)

        // A season is identified by collectionType, not by the absence of
        // `kind`. Apple now returns kind=null on video records, so the former
        // "anything that is not feature-movie is a series" rule classified
        // every film as a series. Order matters: a film's record carries BOTH a
        // trackId (the film) and a collectionId (a bundle it is sold in, e.g.
        // "Iconic Films of the 1990's"), so a season must be ruled out first
        // and the film must key on trackId.
        if collectionType == "TV Season" {
            type = .series
            guard let collectionId else {
                throw DecodingError.dataCorruptedError(
                    forKey: .collectionId, in: c,
                    debugDescription: "TV Season without a collectionId")
            }
            id = "\(collectionId)"
            title = collectionName ?? trackName ?? ""
        } else if kind == "feature-movie" || trackId != nil {
            type = .film
            guard let trackId else {
                throw DecodingError.dataCorruptedError(
                    forKey: .trackId, in: c,
                    debugDescription: "Film without a trackId")
            }
            id = "\(trackId)"
            title = trackName ?? collectionName ?? ""
        } else if let collectionId {
            // A collection that is not a TV season. "Movie Bundle" marks a set
            // of films, such as "Batman 4 Film Collection", which was filed
            // under TV shows. Anything else is a complete-series listing.
            type = collectionType == "Movie Bundle" ? .film : .series
            id = "\(collectionId)"
            title = collectionName ?? trackName ?? ""
        } else {
            throw DecodingError.dataCorruptedError(
                forKey: .trackId, in: c,
                debugDescription: "Record has neither a trackId nor a collectionId")
        }

        guard !title.isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: .trackName, in: c, debugDescription: "Record has no title")
        }

        let releaseDate = try c.decodeIfPresent(String.self, forKey: .releaseDate) ?? ""
        year = Self.year(fromReleaseDate: releaseDate)

        genre = try c.decodeIfPresent(String.self, forKey: .primaryGenreName)

        // Artwork — substitute size token
        let rawArtwork = try c.decodeIfPresent(String.self, forKey: .artworkUrl100) ?? ""
        artworkURL = rawArtwork
            .replacingOccurrences(of: "100x100bb", with: "600x900bb")
            .replacingOccurrences(of: "100x100", with: "600x900")

        // None of these is worth losing the title over, so one that does not
        // decode counts as missing.
        func text(_ key: CodingKeys) -> String? {
            guard let value = try? c.decodeIfPresent(String.self, forKey: key) else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        func number(_ key: CodingKeys) -> Int? {
            guard let value = try? c.decodeIfPresent(Int.self, forKey: key) else { return nil }
            return value > 0 ? value : nil
        }
        synopsis = (text(.longDescription) ?? text(.shortDescription)).map(Self.plain)
        rating = text(.contentAdvisoryRating)
        minutes = number(.trackTimeMillis).map { Int((Double($0) / 60_000).rounded()) }
        // On a film bundle this counts the films in it.
        episodes = type == .series ? number(.trackCount) : nil

        // The store writes -1 for a title it does not sell.
        func amount(_ key: CodingKeys) -> Double? {
            guard let value = try? c.decodeIfPresent(Double.self, forKey: key) else { return nil }
            return value > 0 ? value : nil
        }
        let setPrice = amount(.collectionHdPrice) ?? amount(.collectionPrice)
        let isFilmByItself = type == .film && trackId != nil
        price = isFilmByItself ? amount(.trackHdPrice) ?? amount(.trackPrice) : setPrice
        currency = text(.currency)
        maker = text(.artistName)
        trailer = type == .film ? text(.previewUrl).flatMap(URL.init(string:)) : nil
        showID = type == .series ? number(.artistId).map(String.init) : nil
        if isFilmByItself, let collectionId, let collectionName, (number(.trackCount) ?? 0) > 1 {
            bundle = FilmBundle(id: "\(collectionId)", name: collectionName, price: setPrice)
        }
    }
}
