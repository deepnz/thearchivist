import Foundation

/// Narrows the library to some of its titles, on top of the section and genre.
nonisolated struct LibraryFilter: Equatable {

    enum Watched: CaseIterable {
        case unwatched, watched

        var title: String { self == .unwatched ? "Unwatched" : "Watched" }
    }

    enum Format: CaseIterable {
        case fourK, dolbyVision, atmos, disc, noFourK

        var title: String {
            switch self {
            case .fourK:       return "4K"
            case .dolbyVision: return "Dolby Vision"
            case .atmos:       return "Dolby Atmos"
            case .disc:        return "On Disc"
            case .noFourK:     return "Not in 4K"
            }
        }

        func matches(_ item: LibraryItem, _ facts: TitleFacts?) -> Bool {
            switch self {
            case .fourK:       return facts?.has4K == true
            case .dolbyVision: return facts?.hdr?.localizedCaseInsensitiveContains("Dolby Vision") == true
            case .atmos:       return facts?.hasAtmos == true
            case .disc:        return !item.holding.discs.isEmpty
            // Only where it is known. Until then a title is in neither.
            case .noFourK:     return facts?.checked[.details] != nil && facts?.has4K == false
            }
        }
    }

    enum Length: CaseIterable {
        case short, medium, long

        var title: String {
            switch self {
            case .short:  return "Under 1 h 40"
            case .medium: return "1 h 40 to 2 h 20"
            case .long:   return "Over 2 h 20"
            }
        }

        func contains(_ minutes: Int) -> Bool {
            switch self {
            case .short:  return minutes < 100
            case .medium: return (100...140).contains(minutes)
            case .long:   return minutes > 140
            }
        }
    }

    var watched: Watched? = nil
    var format: Format? = nil
    var length: Length? = nil
    /// The first year of it, such as 1990.
    var decade: Int? = nil

    var isActive: Bool { self != LibraryFilter() }

    /// Whether what it lets through depends on what the services say.
    var needsFacts: Bool { length != nil || (format != nil && format != .disc) }

    /// What is applied, in a few words, for the button.
    var summary: String? {
        let parts = [watched?.title, format?.title, length?.title, decade.map(Self.name(ofDecade:))].compactMap { $0 }
        return parts.count > 1 ? "\(parts.count) filters" : parts.first
    }

    static func name(ofDecade decade: Int) -> String { "\(String(decade))s" }

    static func decade(of year: Int) -> Int? { year > 0 ? year / 10 * 10 : nil }

    func matches(_ item: LibraryItem, _ facts: TitleFacts?) -> Bool {
        if let watched, item.watched != (watched == .watched) { return false }
        if let format, !format.matches(item, facts) { return false }
        if let length {
            guard item.type == .film, let minutes = facts?.minutes, length.contains(minutes) else { return false }
        }
        if let decade, Self.decade(of: item.year) != decade { return false }
        return true
    }
}
