import SwiftUI

/// The landing page, holding the library and the watchlists together.
///
/// The sidebar picks the section: every title, films, TV shows, or a watchlist.
/// The genre pills and the sort then apply to whichever is showing, so there
/// is one grid and one set of controls instead of two similar tabs.
struct LibraryView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var ck: CloudKitService

    /// Switches to the Search tab, for the button on an empty library.
    let openSearch: () -> Void

    @State private var showNewList = false
    @State private var newListName = ""
    @State private var listToRename: Watchlist? = nil
    @State private var renameText = ""
    @State private var listToDelete: Watchlist? = nil
    @State private var showAddTitles = false

    /// Fits an 18-character list name at 28pt Courier Prime and leaves the
    /// grid five columns.
    private let sidebarWidth: CGFloat = 380

    var body: some View {
        let list = watchlistVM.selectedList
        // Filtered and sorted once per render, then shared by the scorecard
        // and the grid.
        let page = libraryVM.page(for: list, genre: list == nil ? libraryVM.selectedGenre
                                                                : watchlistVM.selectedGenre)
        let actions = WatchlistActions(newList: { showNewList = true },
                                       addTitles: { showAddTitles = true },
                                       rename: beginRename,
                                       delete: { listToDelete = $0 })

        NavigationStack {
            ZStack(alignment: .top) {
                ArchiveTheme.background.ignoresSafeArea()

                // An explicit HStack rather than NavigationSplitView. The split
                // view laid the grid out against the full screen width instead
                // of the detail column, so the first poster column rendered
                // underneath the sidebar. Fixed widths make the geometry
                // unambiguous.
                HStack(spacing: 0) {
                    LibrarySidebar(actions: actions)
                        .frame(width: sidebarWidth)
                        .background(ArchiveTheme.surface)

                    Rectangle()
                        .fill(ArchiveTheme.border)
                        .frame(width: 1)
                        .ignoresSafeArea(edges: .vertical)

                    LibrarySectionView(title: list?.name ?? libraryVM.typeFilter.title,
                                       list: list,
                                       page: page,
                                       genre: Binding(get: { page.genre }, set: setGenre),
                                       actions: actions,
                                       openSearch: openSearch)
                }

                // Last, so it draws over the sidebar, whose background runs up
                // behind the tab bar.
                header(for: page.titles)
            }
            .navigationDestination(for: LibraryItem.self) { item in
                DetailSheetView(item: item)
            }
        }
        .fullScreenCover(isPresented: $showAddTitles) {
            AddTitlesView()
        }
        .alert("New List", isPresented: $showNewList) {
            TextField("List name", text: $newListName)
            Button("Create") { createList() }
            Button("Cancel", role: .cancel) { newListName = "" }
        }
        .alert("Rename List", isPresented: Binding(get: { listToRename != nil }, set: { if !$0 { listToRename = nil } })) {
            TextField("New name", text: $renameText)
            Button("Rename") { renameList() }
            Button("Cancel", role: .cancel) { listToRename = nil }
        }
        .alert("Delete List", isPresented: Binding(get: { listToDelete != nil }, set: { if !$0 { listToDelete = nil } })) {
            Button("Delete", role: .destructive) { deleteList() }
            Button("Cancel", role: .cancel) { listToDelete = nil }
        } message: {
            Text("Delete \"\(listToDelete?.name ?? "")\"? This cannot be undone.")
        }
    }

    private func setGenre(_ genre: String?) {
        if watchlistVM.selectedList == nil {
            libraryVM.selectedGenre = genre
        } else {
            watchlistVM.selectedGenre = genre
        }
    }

    // MARK: - Header

    /// Scorecard and wordmark, level with the system tab bar. The tab bar is
    /// centred and leaves both flanks empty, and neither view takes focus, so
    /// using that band costs nothing in navigation.
    private func header(for titles: [LibraryItem]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            scorecard(for: titles)
            Spacer()
            ArchiveWordmark()
        }
        // Lines the scorecard up with the text in the sidebar below it.
        .padding(.leading, 32)
        .padding(.trailing, 60)
        .offset(y: -106)
        .allowsHitTesting(false)
    }

    /// Scorecard: how many films and TV shows the grid is showing, as one small
    /// line. The numerals keep Playfair Display, the display face used for
    /// titles throughout, so the counts read as part of the same set rather
    /// than as UI chrome. Spaced to stay inside the sidebar with a few hundred
    /// titles.
    private func scorecard(for titles: [LibraryItem]) -> some View {
        let films = titles.filter { $0.type == .film }.count
        let shows = titles.count - films
        let filmLabel = films == 1 ? "film" : "films"
        let showLabel = shows == 1 ? "TV show" : "TV shows"
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            score(films, filmLabel.uppercased())
            Text("·")
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
            score(shows, showLabel.uppercased())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(films) \(filmLabel), \(shows) \(showLabel)")
    }

    private func score(_ value: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(String(value))
                .font(ArchiveTheme.titleFont(size: 36))
                .foregroundColor(ArchiveTheme.accent)
            Text(label)
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(2)
        }
    }

    // MARK: - Watchlist actions

    private func createList() {
        if let list = watchlistVM.createList(named: newListName) { save(list) }
        newListName = ""
    }

    private func beginRename(_ list: Watchlist) {
        renameText = list.name
        listToRename = list
    }

    private func renameList() {
        if let list = listToRename,
           let renamed = watchlistVM.rename(list, to: renameText) {
            save(renamed)
        }
        listToRename = nil
    }

    private func deleteList() {
        guard let list = listToDelete else { return }
        watchlistVM.remove(list)
        Task { try? await ck.deleteWatchlist(list) }
        listToDelete = nil
    }

    private func save(_ list: Watchlist) {
        Task { await watchlistVM.save(list, using: ck) }
    }
}

/// What the sidebar and the buttons above the grid can do with watchlists.
/// The page owns the sheet and the alerts these open.
struct WatchlistActions {
    let newList: () -> Void
    let addTitles: () -> Void
    let rename: (Watchlist) -> Void
    let delete: (Watchlist) -> Void
}
