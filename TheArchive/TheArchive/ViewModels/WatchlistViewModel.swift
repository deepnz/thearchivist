import Foundation
import Combine

@MainActor
final class WatchlistViewModel: ObservableObject {
    @Published var watchlists: [Watchlist] = []
    @Published var selectedListID: String? = nil

    var selectedList: Watchlist? {
        watchlists.first { $0.id == selectedListID }
    }

    func pruneStale(liveITunesIDs: Set<String>, using ck: CloudKitService) async {
        for list in watchlists {
            let pruned = CloudKitService.pruneStaleIDs(watchlist: list, liveITunesIDs: liveITunesIDs)
            if pruned.itemIDs != list.itemIDs {
                if let idx = watchlists.firstIndex(where: { $0.id == list.id }) {
                    watchlists[idx] = pruned
                }
                // Keep the saved record so the next edit to this list is an
                // update carrying the server's change tag.
                if let saved = try? await ck.saveWatchlist(pruned),
                   let idx = watchlists.firstIndex(where: { $0.id == saved.id }) {
                    watchlists[idx] = saved
                }
            }
        }
    }
}
