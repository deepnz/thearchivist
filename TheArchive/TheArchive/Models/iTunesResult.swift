import Foundation

// Nonisolated so the responses can be decoded anywhere: under the target's
// default main-actor isolation their Decodable conformances were usable only
// on the main actor.
nonisolated struct iTunesSearchResponse: Decodable {
    let results: [iTunesResult]
}

nonisolated struct iTunesResult: Identifiable, Decodable {
    let id: String           // derived from trackId or collectionId
    let title: String
    let year: Int
    let type: MediaType
    let artworkURL: String   // 600x900bb substituted

    /// Apple's own genre for the title, when the record carries one. Offered as
    /// the starting tag on add; the user is free to change it.
    let genre: String?

    /// Year as a bare 4-digit string, for use in `Text`.
    /// See `LibraryItem.yearText` for why this is needed.
    var yearText: String { String(year) }

    private enum CodingKeys: String, CodingKey {
        case trackId, collectionId, trackName, collectionName
        case releaseDate, wrapperType, kind, collectionType
        case artworkUrl100, primaryGenreName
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
            // A collection that is not flagged as a TV season: a film bundle or
            // a complete-series listing. Both behave as a series here, being
            // several works under one store ID.
            type = .series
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
    }

    /// The release year, or 0 when the record has no usable date.
    ///
    /// Read from the leading digits rather than by parsing the timestamp. The
    /// parse took the year in the device's time zone, so a release dated
    /// "2000-01-01T00:00:00Z" showed as 1999 anywhere west of Greenwich. The
    /// store writes a calendar date as a UTC timestamp, so the date as written
    /// is the one to keep. It also saves building an ISO8601DateFormatter for
    /// every record decoded.
    nonisolated static func year(fromReleaseDate date: String) -> Int {
        let digits = date.prefix(4)
        guard digits.count == 4,
              digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let year = Int(digits)
        else { return 0 }
        return year
    }
}
