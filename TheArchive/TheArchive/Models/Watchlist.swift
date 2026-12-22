import Foundation
import CloudKit

nonisolated struct Watchlist: StoredRecord, Identifiable, Hashable {
    let id: String       // CKRecord.ID recordName (UUID string)
    var name: String
    /// The iTunes IDs of its titles. One that is not in the library stays here
    /// and is not shown: it can be a title that failed to load, or one that
    /// another Apple TV is adding right now. The app used to take those off at
    /// launch, and could lose them that way.
    var itemIDs: [String]
    var ckRecord: CKRecord?

    // Equality is synthesized and covers every field, as in LibraryItem. When
    // it compared only the ID, a row did not redraw once its list had gained
    // or lost a title.
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    func contains(iTunesID: String) -> Bool { itemIDs.contains(iTunesID) }

    /// Titles added on either side are in, and titles removed on either are out.
    func rebased(onto stored: Watchlist, since base: Watchlist?) -> Watchlist {
        var list = stored
        if name != base?.name { list.name = name }
        let before = Set(base?.itemIDs ?? [])
        let removed = before.subtracting(itemIDs)
        let known = before.union(stored.itemIDs)
        list.itemIDs = stored.itemIDs.filter { !removed.contains($0) } + itemIDs.filter { !known.contains($0) }
        return list
    }

    private enum Keys {
        static let name = "name"
        static let itemIDs = "itemIDs"
    }

    static let recordType = "Watchlist"

    func toCKRecord() -> CKRecord {
        let record = ckRecord ?? CKRecord(recordType: Self.recordType,
                                          recordID: CKRecord.ID(recordName: id))
        record[Keys.name] = name
        // See LibraryItem.toCKRecord: an empty array cannot initialize a new
        // list field, and a new watchlist always starts empty.
        if itemIDs.isEmpty {
            record[Keys.itemIDs] = nil
        } else {
            record[Keys.itemIDs] = itemIDs
        }
        return record
    }

    init?(record: CKRecord) {
        guard let name = record[Keys.name] as? String else { return nil }
        self.id = record.recordID.recordName
        self.name = name
        self.itemIDs = record[Keys.itemIDs] as? [String] ?? []
        self.ckRecord = record
    }

    init(id: String, name: String, itemIDs: [String]) {
        self.id = id
        self.name = name
        self.itemIDs = itemIDs
        self.ckRecord = nil
    }
}
