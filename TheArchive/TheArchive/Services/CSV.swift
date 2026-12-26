import Foundation

/// Comma-separated values, as spreadsheets write and read them.
nonisolated enum CSV {

    static func line(_ fields: [String]) -> String {
        fields.map { field in
            field.contains { ",\"\n\r".contains($0) } ? "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : field
        }
        .joined(separator: ",")
    }

    /// The rows of a file. Tabs and semicolons are taken as separators too, when
    /// the first line has more of them than of commas.
    static func rows(_ text: String) -> [[String]] {
        // Windows ends lines with "\r\n", which Swift reads as one character.
        let text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
        let first = text.prefix { $0 != "\n" }
        let separator = [Character(","), "\t", ";"].max { a, b in
            first.filter { $0 == a }.count < first.filter { $0 == b }.count
        } ?? ","

        var rows: [[String]] = [], row: [String] = [], field = "", isQuoted = false
        var rest = text[...]
        while let character = rest.popFirst() {
            switch character {
            case "\"" where isQuoted && rest.first == "\"":
                field.append("\"")
                rest.removeFirst()
            case "\"" where isQuoted || field.isEmpty:
                isQuoted.toggle()
            case separator where !isQuoted:
                row.append(field)
                field = ""
            case "\n" where !isQuoted:
                rows.append(row + [field])
                (row, field) = ([], "")
            default:
                field.append(character)
            }
        }
        if !field.isEmpty || !row.isEmpty { rows.append(row + [field]) }
        return rows.filter { $0.contains { !$0.allSatisfy(\.isWhitespace) } }
    }
}
