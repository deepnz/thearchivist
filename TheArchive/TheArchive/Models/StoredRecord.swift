import CloudKit

/// A title or a watchlist, as CloudKit keeps it.
nonisolated protocol StoredRecord {
    /// The record it was loaded from or last saved as. A save without one is an
    /// insert, which CloudKit rejects once there is a record.
    var ckRecord: CKRecord? { get set }

    init?(record: CKRecord)
    func toCKRecord() -> CKRecord

    /// The stored version with the changes made here since `base` on top of it.
    /// Without a base, everything here counts as changed.
    func rebased(onto stored: Self, since base: Self?) -> Self
}
