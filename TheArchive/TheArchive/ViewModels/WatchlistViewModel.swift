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

    var selectedList: Watchlist? {
        watchlists.first { $0.id == selectedListID }
    }

    // MARK: - Editing
    //
    // Each edit applies at once and returns the list to save, so the page never
    // waits on the network and the edits can be tested without CloudKit.

    /// Adds an empty list and selects it, so the page shows it ready for
    /// titles. Returns nil for a blank name.
    func createList(named name: String) -> Watchlist? {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        let list = Watchlist(id: UUID().uuidString, name: name, itemIDs: [])
        watchlists.append(list)
        selectedListID = list.id
        return list
    }

    /// Returns nil for a blank name.
    func rename(_ list: Watchlist, to name: String) -> Watchlist? {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let i = index(of: list) else { return nil }
        watchlists[i].name = name
        return watchlists[i]
    }

    /// Returns nil when the list already has the title.
    func add(_ item: LibraryItem, to list: Watchlist) -> Watchlist? {
        guard let i = index(of: list),
              !watchlists[i].itemIDs.contains(item.iTunesID) else { return nil }
        watchlists[i].itemIDs.append(item.iTunesID)
        return watchlists[i]
    }

    /// Removes a list. If it was showing, the page returns to the library.
    func remove(_ list: Watchlist) {
        watchlists.removeAll { $0.id == list.id }
        if selectedListID == list.id { selectedListID = nil }
    }

    /// Saves a list and keeps the record CloudKit returns, so a later edit is
    /// an update rather than an insert the server rejects as a duplicate. Only
    /// the record is taken from the reply: titles added while the save was in
    /// flight stay in the list.
    func save(_ list: Watchlist, using ck: CloudKitService) async {
        guard let saved = try? await ck.saveWatchlist(list),
              let i = index(of: saved) else { return }
        watchlists[i].ckRecord = saved.ckRecord
    }

    private func index(of list: Watchlist) -> Int? {
        watchlists.firstIndex { $0.id == list.id }
    }

    func pruneStale(liveITunesIDs: Set<String>, using ck: CloudKitService) async {
        for list in watchlists {
            let pruned = CloudKitService.pruneStaleIDs(watchlist: list, liveITunesIDs: liveITunesIDs)
            if pruned.itemIDs != list.itemIDs {
                if let idx = watchlists.firstIndex(where: { $0.id == list.id }) {
                    watchlists[idx] = pruned
                }
                // Through save(_:using:), so the record CloudKit returns is
                // kept and the next edit to this list is an update.
                await save(pruned, using: ck)
            }
        }
    }
}
