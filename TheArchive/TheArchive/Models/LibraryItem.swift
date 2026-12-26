import Foundation
import CloudKit

nonisolated enum MediaType: String, CaseIterable {
    case film = "film"
    case series = "series"
}

nonisolated struct LibraryItem: CatalogueTitle, StoredRecord, Identifiable, Hashable {
    let id: String            // CKRecord.ID recordName (UUID string)
    var catalogID: String     // display-only: MV-XXXX or SV-XXXX
    var iTunesID: String      // dedup + deep link key
    var title: String
    var year: Int
    var type: MediaType
    var artworkURL: String
    var genres: [String]
    var watched: Bool
    var dateAdded: Date
    /// Owned or wanted, and what else its owner keeps about it.
    var holding = Holding()
    // Preserved so updates retain the server changeTag
    var ckRecord: CKRecord?

    // Equality is synthesized and covers every field. When it compared only the
    // ID, SwiftUI saw no change in a title that had just been marked watched
    // and kept its old poster card, without the checkmark.
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    // MARK: - Catalogue number

    /// The number in its catalogue ID, or nil while it is waiting for one: just
    /// added, or saved while the counter could not be reached.
    var catalogNumber: Int? { Int(catalogID.drop { !$0.isNumber }) }

    /// The catalogue ID as shown. "MV-????" looked like a fault in a title
    /// that is only waiting for its number.
    var catalogLabel: String {
        catalogNumber == nil ? catalogID.replacingOccurrences(of: "?", with: "·") : catalogID
    }

    /// These are all that changes in a title once it is in the library.
    func rebased(onto stored: LibraryItem, since base: LibraryItem?) -> LibraryItem {
        var item = stored
        if catalogID != base?.catalogID { item.catalogID = catalogID }
        if genres != base?.genres { item.genres = genres }
        if watched != base?.watched { item.watched = watched }
        item.holding = holding.rebased(onto: stored.holding, since: base?.holding ?? Holding())
        return item
    }

    // MARK: - CKRecord keys
    private enum Keys {
        static let catalogID = "catalogID"
        static let iTunesID = "iTunesID"
        static let title = "title"
        static let year = "year"
        static let type = "type"
        static let artworkURL = "artworkURL"
        static let genres = "genres"
        static let watched = "watched"
        static let dateAdded = "dateAdded"
        static let holding = "holding"
    }

    static let recordType = "LibraryItem"

    func toCKRecord() -> CKRecord {
        // Reuse the existing record to preserve the server changeTag for updates
        let record = ckRecord ?? CKRecord(recordType: Self.recordType,
                                          recordID: CKRecord.ID(recordName: id))
        record[Keys.catalogID] = catalogID
        record[Keys.iTunesID] = iTunesID
        record[Keys.title] = title
        record[Keys.year] = year
        record[Keys.type] = type.rawValue
        record[Keys.artworkURL] = artworkURL
        // CloudKit cannot infer a list's element type from an empty array when
        // the field does not exist yet: it rejects the save with "cannot use an
        // empty list to initialize a new field". Omitting the key entirely is
        // equivalent, since the decoder already defaults a missing value to [].
        if genres.isEmpty {
            record[Keys.genres] = nil
        } else {
            record[Keys.genres] = genres
        }
        record[Keys.watched] = watched ? 1 : 0
        record[Keys.dateAdded] = dateAdded
        // Left out while there is nothing in it, so that a title which uses none
        // of it saves even where this field has not been deployed.
        record[Keys.holding] = holding.stored
        return record
    }

    init?(record: CKRecord) {
        guard
            let catalogID = record[Keys.catalogID] as? String,
            let iTunesID = record[Keys.iTunesID] as? String,
            let title = record[Keys.title] as? String,
            let year = record[Keys.year] as? Int,
            let typeRaw = record[Keys.type] as? String,
            let type = MediaType(rawValue: typeRaw),
            let artworkURL = record[Keys.artworkURL] as? String,
            let watchedInt = record[Keys.watched] as? Int,
            let dateAdded = record[Keys.dateAdded] as? Date
        else { return nil }

        self.id = record.recordID.recordName
        self.catalogID = catalogID
        self.iTunesID = iTunesID
        self.title = title
        self.year = year
        self.type = type
        self.artworkURL = artworkURL
        // Titles added before the app had its own words for the store's genres
        // get them here, and keep them once the title is next changed.
        self.genres = Genre.tags(from: record[Keys.genres] as? [String] ?? [])
        self.watched = watchedInt == 1
        self.dateAdded = dateAdded
        self.holding = Holding(stored: record[Keys.holding] as? String)
        self.ckRecord = record
    }

    init(id: String, catalogID: String, iTunesID: String, title: String, year: Int,
         type: MediaType, artworkURL: String, genres: [String], watched: Bool, dateAdded: Date,
         holding: Holding = Holding()) {
        self.id = id
        self.catalogID = catalogID
        self.iTunesID = iTunesID
        self.title = title
        self.year = year
        self.type = type
        self.artworkURL = artworkURL
        self.genres = genres
        self.watched = watched
        self.dateAdded = dateAdded
        self.holding = holding
        self.ckRecord = nil
    }
}
