import CloudKit
import Foundation

/// Keeps the library in the private database of the device's iCloud account.
@MainActor
final class CloudKitService: LibraryStore {
    private let container: CKContainer
    private var db: CKDatabase { container.privateCloudDatabase }

    init(containerID: String = "iCloud.deepak-nalla.TheArchive") {
        container = CKContainer(identifier: containerID)
    }

    // MARK: - CatalogID helpers (static, testable)

    nonisolated static func formatCatalogID(type: MediaType, count: Int) -> String {
        let prefix = type == .film ? "MV" : "SV"
        return "\(prefix)-\(String(format: "%04d", count))"
    }

    nonisolated static func fallbackCatalogID(type: MediaType) -> String {
        type == .film ? "MV-????" : "SV-????"
    }

    nonisolated static func pruneStaleIDs(watchlist: Watchlist, liveITunesIDs: Set<String>) -> Watchlist {
        var updated = watchlist
        updated.itemIDs = watchlist.itemIDs.filter { liveITunesIDs.contains($0) }
        return updated
    }

    // MARK: - Library Items

    func fetchAllItems() async throws -> [LibraryItem] {
        let query = CKQuery(recordType: LibraryItem.recordType,
                            predicate: NSPredicate(value: true))
        var items: [LibraryItem] = []
        var cursor: CKQueryOperation.Cursor? = nil
        repeat {
            let (results, nextCursor) = cursor == nil
                ? try await db.records(matching: query)
                : try await db.records(continuingMatchFrom: cursor!)
            items += results.compactMap { _, result in try? result.get() }
                            .compactMap { LibraryItem(record: $0) }
            cursor = nextCursor
        } while cursor != nil
        return items
    }

    // Logging here catches every failure in one place. The error is still
    // rethrown, so that the caller can keep the change and send it again.

    /// Saves an item and returns it carrying the server's record.
    ///
    /// Callers must keep the returned value. A LibraryItem built from the
    /// memberwise initialiser has no ckRecord, so toCKRecord() constructs a
    /// fresh CKRecord with the same ID; saving that a second time is an insert,
    /// and CloudKit rejects it with "record to insert already exists". Holding
    /// the saved record means later edits are updates, and it preserves the
    /// changeTag needed for conflict detection.
    @discardableResult
    func saveItem(_ item: LibraryItem) async throws -> LibraryItem {
        var saved = item
        do {
            // Keep the record the server returns, not the one sent: it is the
            // one carrying the change tag the next save has to present.
            do {
                saved.ckRecord = try await db.save(item.toCKRecord())
            } catch let error as CKError where error.code == .serverRecordChanged {
                // Another Apple TV on this account changed the title since this
                // one loaded it. The latest change is the one to keep.
                guard let server = error.serverRecord else { throw error }
                saved.ckRecord = server
                saved.ckRecord = try await db.save(saved.toCKRecord())
            }
            return saved
        } catch {
            AppEventLog.record(.saveItemFailure, error: error,
                               context: "\(item.catalogID) \(item.title)")
            throw error
        }
    }

    func deleteItem(_ item: LibraryItem) async throws {
        let recordID = CKRecord.ID(recordName: item.id)
        do {
            try await db.deleteRecord(withID: recordID)
        } catch let error as CKError where error.code == .unknownItem {
            // Already gone, which is what was asked for.
        } catch {
            AppEventLog.record(.deleteItemFailure, error: error,
                               context: "\(item.catalogID) \(item.title)")
            throw error
        }
    }

    // MARK: - LibraryCounter

    private let counterRecordID = CKRecord.ID(recordName: "library-counter")

    /// Counts on from the counter record, or from `highest` where the library
    /// is ahead of it, so a number already on a title is never handed out
    /// again.
    func nextCatalogID(type: MediaType, above highest: Int) async -> String {
        // The wait before each retry. There is none after the last attempt:
        // only the fallback follows it, and waiting there held up the add by
        // another two seconds for nothing.
        let backoff: [UInt64] = [500_000_000, 1_000_000_000]
        for attempt in 0...backoff.count {
            do {
                let counter = (try? await db.record(for: counterRecordID))
                    ?? CKRecord(recordType: "LibraryCounter", recordID: counterRecordID)

                let key = type == .film ? "filmCount" : "seriesCount"
                let current = counter[key] as? Int ?? 0
                let next = max(current, highest) + 1
                counter[key] = next

                let op = CKModifyRecordsOperation(recordsToSave: [counter])
                op.savePolicy = .ifServerRecordUnchanged
                try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                    op.modifyRecordsResultBlock = { result in
                        switch result {
                        case .success: cont.resume()
                        case .failure(let e): cont.resume(throwing: e)
                        }
                    }
                    db.add(op)
                }
                return Self.formatCatalogID(type: type, count: next)
            } catch {
                // Conflict — wait with exponential backoff then retry.
                guard attempt < backoff.count else { break }
                try? await Task.sleep(nanoseconds: backoff[attempt])
            }
        }
        // All retries lost the race or CloudKit was unreachable. The item keeps
        // a placeholder until the library next loads, so make it visible.
        AppEventLog.record(.catalogIDFallback,
                           message: "all 3 attempts failed; using placeholder",
                           context: Self.fallbackCatalogID(type: type))
        return Self.fallbackCatalogID(type: type)
    }

    // MARK: - Watchlists

    func fetchAllWatchlists() async throws -> [Watchlist] {
        let query = CKQuery(recordType: Watchlist.recordType,
                            predicate: NSPredicate(value: true))
        var lists: [Watchlist] = []
        var cursor: CKQueryOperation.Cursor? = nil
        repeat {
            let (results, nextCursor) = cursor == nil
                ? try await db.records(matching: query)
                : try await db.records(continuingMatchFrom: cursor!)
            lists += results.compactMap { _, result in try? result.get() }
                            .compactMap { Watchlist(record: $0) }
            cursor = nextCursor
        } while cursor != nil
        // CloudKit returns records in no particular order, which moved the
        // lists around the sidebar from one launch to the next. New lists join
        // at the end, so oldest first keeps every list where it was.
        return lists.sorted {
            ($0.ckRecord?.creationDate ?? .distantFuture) < ($1.ckRecord?.creationDate ?? .distantFuture)
        }
    }

    /// Saves a watchlist and returns it as stored, carrying the server's
    /// record. See saveItem for why the caller must keep the returned value.
    @discardableResult
    func saveWatchlist(_ list: Watchlist) async throws -> Watchlist {
        var saved = list
        do {
            do {
                saved.ckRecord = try await db.save(list.toCKRecord())
            } catch let error as CKError where error.code == .serverRecordChanged {
                // Another Apple TV on this account changed the list since this
                // one loaded it. Keep the titles added and removed on both.
                guard let server = error.serverRecord,
                      let theirs = Watchlist(record: server) else { throw error }
                let base = error.ancestorRecord.flatMap(Watchlist.init(record:))
                saved.itemIDs = Watchlist.merge(list.itemIDs, with: theirs.itemIDs,
                                                since: base?.itemIDs ?? [])
                saved.ckRecord = server
                saved.ckRecord = try await db.save(saved.toCKRecord())
            }
            return saved
        } catch {
            AppEventLog.record(.saveWatchlistFailure, error: error, context: list.name)
            throw error
        }
    }

    func deleteWatchlist(_ list: Watchlist) async throws {
        let recordID = CKRecord.ID(recordName: list.id)
        do {
            try await db.deleteRecord(withID: recordID)
        } catch let error as CKError where error.code == .unknownItem {
            // Already gone, which is what was asked for.
        } catch {
            AppEventLog.record(.deleteWatchlistFailure, error: error, context: list.name)
            throw error
        }
    }
}
