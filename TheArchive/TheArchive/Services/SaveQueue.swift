import Foundation

/// Sends changes to the store one at a time for each record.
///
/// Two saves of one record in flight together race: CloudKit rejects the
/// second, or the older one lands last and undoes the newer. Here a change made
/// while a save is running waits for it to finish. Only the latest waiting
/// change is kept, because each save sends the record as it is at that moment.
///
/// A change that fails is kept and sent again with `retryFailed()`, or after
/// the next change that succeeds, so an edit made offline is not lost as long as
/// the app stays open.
@MainActor
final class SaveQueue {
    typealias Change = () async throws -> Void

    /// Called with the IDs of the records whose latest change is not saved,
    /// each time that set changes.
    var onFailuresChanged: (Set<String>) -> Void = { _ in }

    private var running: Set<String> = []
    private var waiting: [String: Change] = [:]
    private var failed: [String: Change] = [:] {
        didSet {
            if Set(failed.keys) != Set(oldValue.keys) { onFailuresChanged(Set(failed.keys)) }
        }
    }

    /// Whether a change to this record is on its way to the store.
    func isRunning(_ id: String) -> Bool { running.contains(id) }

    /// Runs `change` once any earlier change to the same record has finished.
    func send(_ id: String, _ change: @escaping Change) {
        guard !running.contains(id) else {
            waiting[id] = change
            return
        }
        running.insert(id)
        Task {
            var next: Change? = change
            while let current = next {
                do {
                    try await current()
                    failed[id] = nil
                    // The store can be reached again, so the rest can go too.
                    retryFailed()
                } catch {
                    failed[id] = current
                }
                next = waiting.removeValue(forKey: id)
            }
            running.remove(id)
        }
    }

    /// Drops changes to a record that is gone and was never stored.
    func forget(_ id: String) {
        waiting[id] = nil
        failed[id] = nil
    }

    /// Sends every failed change again. One already being sent is left to
    /// finish: a delete can be waiting behind it, and must not be replaced.
    func retryFailed() {
        for (id, change) in failed where !running.contains(id) { send(id, change) }
    }
}
