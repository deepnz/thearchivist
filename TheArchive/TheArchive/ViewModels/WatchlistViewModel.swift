import Foundation
import Combine

@MainActor
final class WatchlistViewModel: ObservableObject {
    @Published var watchlists: [Watchlist] = []

    /// The list the Library page is showing. Nil shows the library itself.
    @Published var selectedListID: String? = nil {
        didSet { if selectedListID != oldValue { selectedGenre = nil } }
    }

    /// The genre narrowing that list. Every list opens whole, and the library
    /// keeps its own genre for when you go back to it.
    @Published var selectedGenre: String? = nil

    /// Lists whose latest change has not reached the store.
    @Published private(set) var unsavedIDs: Set<String> = []

    /// A list that could not be deleted and is back. Cleared by the page that
    /// says so.
    @Published var removalFailure: Watchlist? = nil

    private let store: LibraryStore
    private let queue = SaveQueue()

    init(store: LibraryStore) {
        self.store = store
        queue.onFailuresChanged = { [weak self] in self?.unsavedIDs = $0 }
    }

    var selectedList: Watchlist? {
        watchlists.first { $0.id == selectedListID }
    }

    /// The lists a title is on.
    func lists(containing iTunesID: String) -> [Watchlist] {
        watchlists.filter { $0.contains(iTunesID: iTunesID) }
    }

    // MARK: - Editing
    //
    // Each edit shows at once and is saved behind it, so no page waits on the
    // network.

    /// Adds a list holding the given titles. Returns nil for a blank name.
    ///
    /// It is not opened in the Library: a list made on a title's page would
    /// otherwise move the Library page underneath to it.
    @discardableResult
    func createList(named name: String, holding itemIDs: [String] = []) -> Watchlist? {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        let list = Watchlist(id: UUID().uuidString, name: name, itemIDs: itemIDs)
        watchlists.append(list)
        save(list.id)
        return list
    }

    /// Ignores a blank name.
    func rename(_ list: Watchlist, to name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        edit(list.id) { $0.name = name }
    }

    /// Puts a title on a list, unless it is on it already.
    func add(_ iTunesID: String, to listID: String) {
        edit(listID) { if !$0.contains(iTunesID: iTunesID) { $0.itemIDs.append(iTunesID) } }
    }

    func take(_ iTunesID: String, off listID: String) {
        edit(listID) { $0.itemIDs.removeAll { $0 == iTunesID } }
    }

    /// Deletes a list. If it was showing, the page returns to the library.
    func remove(_ list: Watchlist) {
        guard let i = index(of: list.id) else { return }
        let removed = watchlists.remove(at: i)
        if selectedListID == list.id { selectedListID = nil }
        guard removed.ckRecord != nil || queue.isRunning(removed.id) else {
            queue.forget(removed.id)
            return
        }
        queue.send(removed.id) { [weak self] in
            guard let self else { return }
            do {
                try await store.deleteWatchlist(removed)
            } catch {
                watchlists.insert(removed, at: min(i, watchlists.count))
                removalFailure = removed
            }
        }
    }

    /// Takes in the lists as the store has them, keeping any made here while
    /// they could not be loaded.
    func load(_ stored: [Watchlist]) {
        let known = Set(stored.map(\.id))
        watchlists = stored + watchlists.filter { !known.contains($0.id) }
    }

    /// Takes titles that have left the library off every list.
    func pruneStale(liveITunesIDs: Set<String>) {
        for list in watchlists {
            let pruned = CloudKitService.pruneStaleIDs(watchlist: list, liveITunesIDs: liveITunesIDs)
            edit(list.id) { $0.itemIDs = pruned.itemIDs }
        }
    }

    /// Sends the changes that could not be saved again.
    func retryUnsaved() { queue.retryFailed() }

    private func edit(_ id: String, _ change: (inout Watchlist) -> Void) {
        guard let i = index(of: id) else { return }
        var list = watchlists[i]
        change(&list)
        guard list != watchlists[i] else { return }
        watchlists[i] = list
        save(id)
    }

    /// Saves a list as it is when its turn comes, and keeps the record the
    /// store returns, so that the next save is an update rather than an insert
    /// the store rejects as a duplicate.
    private func save(_ id: String) {
        queue.send(id) { [weak self] in
            guard let self, let sent = watchlists.first(where: { $0.id == id }) else { return }
            let saved = try await store.saveWatchlist(sent)
            guard let i = index(of: id) else { return }
            watchlists[i].ckRecord = saved.ckRecord
            // The stored list can also hold titles added on another Apple TV.
            // Unless this list was edited meanwhile, it now shows them too.
            if watchlists[i].itemIDs == sent.itemIDs { watchlists[i].itemIDs = saved.itemIDs }
        }
    }

    private func index(of id: String) -> Int? {
        watchlists.firstIndex { $0.id == id }
    }
}
