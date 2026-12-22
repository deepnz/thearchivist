import SwiftUI
import Combine
import CloudKit

@main
struct TheArchiveApp: App {
    @StateObject private var libraryVM = LibraryViewModel(store: TheArchiveApp.store)
    @StateObject private var searchVM = SearchViewModel(services: .live)
    @StateObject private var watchlistVM = WatchlistViewModel(store: TheArchiveApp.store)
    @State private var selectedTab = TabTag.library
    /// How many times Back in Search has led to the list it was opened for.
    @State private var returnsFromSearch = 0

    #if DEBUG && targetEnvironment(simulator)
    private static let store = SimulatorStore()
    #else
    private static let store = CloudKitService()
    #endif

    /// Tags are bound to the view, not the position, so -uiPreviewTab keeps
    /// working. 1 was Watchlists, which is now part of the Library page.
    private enum TabTag {
        static let library = 0
        static let search = 2
    }

    var body: some Scene {
        WindowGroup {
            // No sign-in. CloudKit's private database is already scoped to the
            // iCloud account on the device, so the library is per-user without
            // the app tracking an identity of its own. Sign in with Apple gated
            // nothing: CloudKitService never read the user ID it produced.
            //
            // Library leads and is where the app opens. A fresh install lands
            // on an empty library, whose button goes straight to Search.
            TabView(selection: $selectedTab) {
                LibraryView(openSearch: openSearch(for:), returns: returnsFromSearch,
                            reload: { Task { await loadData() } })
                    .tabItem { Label("Library", systemImage: "film") }
                    .tag(TabTag.library)
                SearchView(returnToList: returnFromSearch)
                    .tabItem { Label("Search Apple TV", systemImage: "magnifyingglass") }
                    .tag(TabTag.search)
            }
            .onExitCommand(perform: backFromSearchTab)
            .onAppear {
                #if DEBUG && targetEnvironment(simulator)
                if let tab = UIPreviewFlags.requestedTab {
                    // 1 opens Library, and the first watchlist is selected
                    // below once the lists have loaded.
                    selectedTab = tab == 1 ? TabTag.library : tab
                }
                #endif
            }
            .task {
                libraryVM.startMonitoring()
                await loadData()
                #if DEBUG && targetEnvironment(simulator)
                // Select after loadData, so the list exists to select.
                if UIPreviewFlags.requestedTab == 1, watchlistVM.selectedListID == nil {
                    watchlistVM.selectedListID = watchlistVM.watchlists.first?.id
                }
                #endif
            }
            .onChange(of: selectedTab) { _, tab in
                // Back in the Library, the errand that led to Search is over.
                if tab == TabTag.library { searchVM.targetListID = nil }
            }
            .onChange(of: libraryVM.isOffline) { _, isOffline in
                if !isOffline { connectionRestored() }
            }
            .preferredColorScheme(.dark)
            .overlay(GrainOverlay().ignoresSafeArea())
            .environmentObject(libraryVM)
            .environmentObject(searchVM)
            .environmentObject(watchlistVM)
            .task {
                // Resolved before the user can reach Search: every request in
                // that path needs the storefront, and StoreKit only offers it
                // asynchronously. Until this lands the device locale stands in.
                await Storefront.refresh()

                // Written on every launch so the dashboard shows whether the
                // device can reach CloudKit at all.
                AppEventLog.record(.launch, message: "app launched")
            }
            #if DEBUG && targetEnvironment(simulator)
            .onReceive(libraryVM.objectWillChange) { _ in
                DispatchQueue.main.async {
                    SimDevStore.save(items: libraryVM.items, lists: watchlistVM.watchlists)
                }
            }
            .onReceive(watchlistVM.objectWillChange) { _ in
                DispatchQueue.main.async {
                    SimDevStore.save(items: libraryVM.items, lists: watchlistVM.watchlists)
                }
            }
            #endif
        }
    }

    /// Goes to Search, to find something for a watchlist or for the library.
    private func openSearch(for list: Watchlist?) {
        searchVM.targetListID = list?.id
        selectedTab = TabTag.search
    }

    /// What Back does on the tab bar. Search opens with focus on its tab, where
    /// Back would leave the app, and someone who came from a watchlist expects
    /// to go back there.
    private var backFromSearchTab: (() -> Void)? {
        searchVM.targetListID == nil ? nil : { returnFromSearch() }
    }

    /// Goes back to the watchlist that Search was opened for.
    private func returnFromSearch() {
        returnsFromSearch += 1
        selectedTab = TabTag.library
    }

    /// Carries on with what the lost connection interrupted.
    private func connectionRestored() {
        libraryVM.retryUnsaved()
        watchlistVM.retryUnsaved()
        searchVM.connectionRestored()
        if libraryVM.loadError != nil { Task { await loadData() } }
    }

    private func loadData() async {
        libraryVM.isLoading = true
        defer { libraryVM.isLoading = false }

        #if DEBUG && targetEnvironment(simulator)
        // Simulator has no iCloud — load from local JSON cache instead of CloudKit.
        let (items, lists) = SimDevStore.load()
        libraryVM.load(items)
        watchlistVM.load(lists)
        return
        #else
        do {
            let fetchedItems = try await TheArchiveApp.store.fetchAllItems()
            let fetchedLists = try await TheArchiveApp.store.fetchAllWatchlists()
            libraryVM.load(fetchedItems)
            watchlistVM.load(fetchedLists)
            libraryVM.loadError = nil
            watchlistVM.pruneStale(liveITunesIDs: Set(libraryVM.items.map(\.iTunesID)))
        } catch {
            // Fetch failed — preserve existing local state rather than wiping it.
            print("loadData failed: \(error.localizedDescription)")
            AppEventLog.record(.fetchFailure, error: error)

            // "Did not find record type" is the expected response on a fresh
            // account: nothing has been saved yet, so the type does not exist.
            // That is a genuinely empty library, not an error worth alarming
            // anyone about.
            let ckError = error as NSError
            let isMissingRecordType = ckError.domain == CKErrorDomain
                && ckError.code == CKError.Code.unknownItem.rawValue

            libraryVM.loadError = isMissingRecordType ? nil : ckError.localizedDescription
        }
        #endif
    }
}
