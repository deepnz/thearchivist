import Foundation

/// A disc a title is owned on, besides the copy in the Apple TV app.
nonisolated enum Disc: String, Codable, CaseIterable {
    case uhd, bluRay, dvd

    var title: String {
        switch self {
        case .uhd:    return "4K UHD"
        case .bluRay: return "Blu-ray"
        case .dvd:    return "DVD"
        }
    }
}

/// What a collector keeps about a title of theirs: whether it is owned or still
/// wanted, what it cost, and what they made of it.
///
/// Stored as JSON in one field of the title's record. The app reads and writes
/// CloudKit's Production environment, which refuses a field that has not been
/// deployed to it, so a field for each of these would mean a trip to the
/// CloudKit dashboard for every one, and for every one added later.
nonisolated struct Holding: Codable, Equatable {
    /// Wanted rather than owned. A title saved before this existed is owned:
    /// the library was a list of what someone has.
    var isWanted = false
    /// The price a wanted title is worth buying at.
    var targetPrice: Double? = nil
    var pricePaid: Double? = nil
    /// One to five, or nil while it has none.
    var stars: Int? = nil
    var discs: [Disc] = []
    var lastWatched: Date? = nil
    var notes: String? = nil

    /// Every change made here since `base`, on top of the stored version.
    func rebased(onto stored: Holding, since base: Holding) -> Holding {
        var result = stored
        func keep<Value: Equatable>(_ path: WritableKeyPath<Holding, Value>) {
            if self[keyPath: path] != base[keyPath: path] { result[keyPath: path] = self[keyPath: path] }
        }
        keep(\.isWanted)
        keep(\.targetPrice)
        keep(\.pricePaid)
        keep(\.stars)
        keep(\.discs)
        keep(\.lastWatched)
        keep(\.notes)
        return result
    }
}

// In an extension, so the struct keeps its memberwise initialiser.
nonisolated extension Holding {
    private enum CodingKeys: String, CodingKey {
        case isWanted, targetPrice, pricePaid, stars, discs, lastWatched, notes
    }

    /// Reads what is there. A field added later, or one that another version of
    /// the app wrote differently, must not cost the rest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<Value: Decodable>(_ key: CodingKeys) -> Value? {
            (try? c.decodeIfPresent(Value.self, forKey: key)) ?? nil
        }
        isWanted = value(.isWanted) ?? false
        targetPrice = value(.targetPrice)
        pricePaid = value(.pricePaid)
        stars = value(.stars)
        discs = (value(.discs) as [String]? ?? []).compactMap(Disc.init(rawValue:))
        lastWatched = value(.lastWatched)
        notes = value(.notes)
    }

    /// As stored, or nil when there is nothing to keep: most titles then need
    /// no field at all.
    var stored: String? {
        guard self != Holding() else { return nil }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) }
    }

    init(stored: String?) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        self = stored.flatMap { try? decoder.decode(Holding.self, from: Data($0.utf8)) } ?? Holding()
    }
}
