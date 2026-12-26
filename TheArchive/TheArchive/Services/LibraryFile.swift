import Foundation

/// The library as a spreadsheet, and lists of titles from elsewhere.
///
/// What it writes it can read back with nothing lost, so a file saved on a
/// computer is a backup. It also takes in a plain list of titles, links from
/// CheapCharts or Apple, and the files of other services, such as Letterboxd.
nonisolated enum LibraryFile {

    /// One line of a file to import.
    struct Entry: Equatable {
        var storeID: String? = nil
        var title = ""
        var year: Int? = nil
        /// Nil where the file does not say.
        var isWanted: Bool? = nil
        var holding = Holding()
        var watched = false
        var genres: [String] = []
        var lists: [String] = []

        /// How to name it when it could not be found.
        var label: String {
            let name = title.isEmpty ? storeID ?? "" : title
            return year.map { "\(name) (\($0))" } ?? name
        }
    }

    // MARK: - Writing

    private enum Column: String, CaseIterable {
        case number = "Catalogue number", title = "Title", year = "Year", type = "Type", status = "Status"
        case genres = "Genres", watched = "Watched", lastWatched = "Last watched", stars = "Stars", discs = "Discs"
        case paid = "Price paid", target = "Target price", price = "Price today", formats = "Formats"
        case director = "Director", length = "Minutes", lists = "Watchlists", notes = "Notes", added = "Added"
        case storeID = "iTunes ID"
    }

    static func export(_ items: [LibraryItem], lists: [Watchlist], facts: [String: TitleFacts]) -> String {
        let rows = items.map { item -> String in
            let facts = facts[item.iTunesID]
            let holding = item.holding
            return CSV.line(Column.allCases.map { column in
                switch column {
                case .number:      return item.catalogID
                case .title:       return item.title
                case .year:        return item.year > 0 ? item.yearText : ""
                case .type:        return item.type == .film ? "Film" : "TV Show"
                case .status:      return holding.isWanted ? "Wanted" : "Owned"
                case .genres:      return join(item.genres)
                case .watched:     return item.watched ? "Yes" : "No"
                case .lastWatched: return holding.lastWatched.map(day) ?? ""
                case .stars:       return holding.stars.map(String.init) ?? ""
                case .discs:       return join(holding.discs.map(\.title))
                case .paid:        return holding.pricePaid.map(amount) ?? ""
                case .target:      return holding.targetPrice.map(amount) ?? ""
                case .price:       return facts?.price.map(amount) ?? ""
                case .formats:     return join(facts?.formats ?? [])
                case .director:    return item.type == .film ? facts?.maker ?? "" : ""
                case .length:      return facts?.minutes.map(String.init) ?? ""
                case .lists:       return join(lists.filter { $0.contains(iTunesID: item.iTunesID) }.map(\.name))
                case .notes:       return holding.notes ?? ""
                case .added:       return day(item.dateAdded)
                case .storeID:     return item.iTunesID
                }
            })
        }
        return ([CSV.line(Column.allCases.map(\.rawValue))] + rows).joined(separator: "\r\n") + "\r\n"
    }

    private static func join(_ values: [String]) -> String { values.joined(separator: "; ") }
    private static func amount(_ value: Double) -> String { String(format: "%.2f", value) }
    private static let dayStyle = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
    private static func day(_ date: Date) -> String { date.formatted(dayStyle) }

    // MARK: - Reading

    static func read(_ text: String) -> [Entry] {
        let rows = CSV.rows(text)
        guard let header = rows.first.map({ $0.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } }) else { return [] }
        let titleNames = ["title", "name", "movie", "film", "item"]
        // A file with named columns, if one of them is the title. By itself the
        // word can be a film, so there must be another.
        if header.count > 1, header.contains(where: titleNames.contains) {
            return rows.dropFirst().compactMap { entry($0, header, titleNames) }
        }
        return text.split(whereSeparator: \.isNewline).compactMap { entry(line: String($0)) }
    }

    private static func entry(_ row: [String], _ header: [String], _ titleNames: [String]) -> Entry? {
        func value(_ names: [String]) -> String? {
            for name in names {
                guard let i = header.firstIndex(of: name), i < row.count else { continue }
                let text = row[i].trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { return text }
            }
            return nil
        }
        func value(_ column: Column) -> String? { value([column.rawValue.lowercased()]) }
        func list(_ column: Column) -> [String] {
            (value(column) ?? "").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        func amount(_ column: Column) -> Double? {
            value(column).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }.flatMap { $0 >= 0 ? $0 : nil }
        }

        var entry = Entry()
        entry.title = value(titleNames) ?? ""
        entry.year = value([Column.year.rawValue.lowercased(), "release year"]).flatMap { Int($0.prefix(4)) }
        entry.storeID = value([Column.storeID.rawValue.lowercased(), "itunesid", "store id"]).flatMap { storeID($0) }
            ?? row.compactMap { storeID(inLink: $0) }.first
        guard entry.storeID != nil || !entry.title.isEmpty else { return nil }

        switch value(.status)?.lowercased() {
        case "wanted": entry.isWanted = true
        case "owned":  entry.isWanted = false
        default: break
        }
        entry.watched = ["yes", "true", "1"].contains(value(.watched)?.lowercased())
        entry.genres = list(.genres)
        entry.lists = list(.lists)
        entry.holding.stars = value(.stars).flatMap(Int.init).flatMap { (1...5).contains($0) ? $0 : nil }
        entry.holding.discs = Disc.allCases.filter { list(.discs).contains($0.title) }
        entry.holding.pricePaid = amount(.paid)
        entry.holding.targetPrice = amount(.target)
        entry.holding.lastWatched = value(.lastWatched).flatMap { try? Date($0, strategy: dayStyle) }
        entry.holding.notes = value(.notes)
        return entry
    }

    /// A line by itself: a link, an iTunes ID, or a title with or without its
    /// year in brackets.
    private static func entry(line: String) -> Entry? {
        var line = line.trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty, !line.hasPrefix("#") else { return nil }
        if let id = storeID(inLink: line) ?? storeID(line) { return Entry(storeID: id) }
        // What lists copied from elsewhere put in front.
        if let bullet = line.range(of: #"^(?:[-*•]|\d{1,3}[.)])\s+"#, options: .regularExpression) {
            line.removeSubrange(bullet)
        }
        var entry = Entry(title: line)
        if let year = line.range(of: #"\s*\(\d{4}\)\s*$"#, options: .regularExpression), year.lowerBound > line.startIndex {
            entry.year = Int(line[year].filter(\.isNumber))
            entry.title = String(line[..<year.lowerBound])
        }
        return entry
    }

    /// An iTunes ID by itself. A shorter number is a title, such as "1917".
    private static func storeID(_ text: String) -> String? {
        (8...12).contains(text.count) && text.allSatisfy { $0.isASCII && $0.isNumber } ? text : nil
    }

    /// The iTunes ID in a link to CheapCharts or to Apple.
    private static func storeID(inLink text: String) -> String? {
        guard text.contains("cheapcharts.") || text.contains("apple.com"),
              let range = text.range(of: #"(?:/id|/movies/|/seasons/)\d{6,12}"#, options: .regularExpression)
        else { return nil }
        return String(text[range].reversed().prefix(while: \.isNumber).reversed())
    }
}
