import SwiftUI

/// What can have focus on the Library page. One value for the whole page, so
/// that it can put focus back after a page over it has closed.
enum LibraryFocus: Hashable {
    /// A row of the sidebar.
    case section(TypeFilter), list(String), newList
    case poster(String)
    case addTitles, rename, delete, sort
    /// The button in a section that has nothing to show.
    case emptyAction
}

/// The landing page, holding the library and the watchlists together.
///
/// The sidebar picks the section: every title, films, TV shows, or a watchlist.
/// The genre pills and the sort then apply to whichever is showing, so there
/// is one grid and one set of controls instead of two similar tabs.
struct LibraryView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel

    /// Switches to the Search tab, to find something for the given list, or
    /// for the library when there is none.
    let openSearch: (Watchlist?) -> Void
    /// Loads the library again after it failed to load.
    let reload: () -> Void

    @FocusState private var focus: LibraryFocus?

    /// The poster focus last left, so coming back from the sidebar or the tab
    /// bar picks up there.
    @State private var lastPoster: String? = nil

    /// Whether another screen covers this one: a title, the picker, or the
    /// keyboard. Focus can pass over the sidebar while one closes, which must
    /// not change the section.
    @State private var isCovered = false

    @State private var openTitle: LibraryItem? = nil
    @State private var showAddTitles = false
    @State private var prompt: TextPrompt? = nil
    @State private var listToDelete: Watchlist? = nil

    /// Fits an 18-character list name at 28pt Courier Prime and leaves the
    /// grid five columns.
    private let sidebarWidth: CGFloat = 380

    /// What decides which titles the grid holds, and their order.
    private struct Showing: Equatable {
        let listID: String?
        let type: TypeFilter
        let genre: String?
        let order: SortOrder
    }

    var body: some View {
        let list = watchlistVM.selectedList
        // Filtered and sorted once per render, then shared by the scorecard
        // and the grid.
        let page = libraryVM.page(for: list, genre: list == nil ? libraryVM.selectedGenre
                                                                : watchlistVM.selectedGenre)
        let actions = WatchlistActions(newList: askForListName,
                                       addTitles: addTitles,
                                       rename: askForNewName,
                                       delete: { listToDelete = $0 })

        ZStack(alignment: .top) {
            ArchiveTheme.background.ignoresSafeArea()

            // An explicit HStack rather than NavigationSplitView. The split
            // view laid the grid out against the full screen width instead
            // of the detail column, so the first poster column rendered
            // underneath the sidebar. Fixed widths make the geometry
            // unambiguous.
            HStack(spacing: 0) {
                LibrarySidebar(focus: $focus, actions: actions)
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
                                   focus: $focus,
                                   entryPoint: entryPoint(page.titles),
                                   actions: actions,
                                   openTitle: open,
                                   openSearch: { openSearch(list) },
                                   reload: reload)
            }

            // Last, so it draws over the sidebar, whose background runs up
            // behind the tab bar.
            header(for: page.titles)
        }
        .onChange(of: focus) { _, target in focusMoved(to: target) }
        .onChange(of: page.titles.map(\.id)) { old, new in titlesChanged(from: old, to: new) }
        .onChange(of: Showing(listID: list?.id, type: libraryVM.typeFilter, genre: page.genre,
                              order: libraryVM.sortOrder)) { _, _ in lastPoster = nil }
        .fullScreenCover(item: $openTitle, onDismiss: uncovered) { item in
            TitleView(title: iTunesResult(item), origin: .library)
        }
        .fullScreenCover(isPresented: $showAddTitles, onDismiss: uncovered) {
            if let list = watchlistVM.selectedList {
                AddTitlesView(list: list) {
                    showAddTitles = false
                    openSearch(list)
                }
            }
        }
        .textPrompt($prompt)
        .alert("Delete List", isPresented: Binding(get: { listToDelete != nil }, set: { if !$0 { listToDelete = nil } })) {
            Button("Delete", role: .destructive) {
                if let list = listToDelete { delete(list) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Delete “\(listToDelete?.name ?? "")”? Its titles stay in your library.")
        }
        .alert("Couldn’t Reach iCloud", isPresented: hasRemovalFailure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("“\(libraryVM.removalFailure?.title ?? watchlistVM.removalFailure?.name ?? "")” is back where it was. Try again in a moment.")
        }
    }

    private var hasRemovalFailure: Binding<Bool> {
        Binding(get: { libraryVM.removalFailure != nil || watchlistVM.removalFailure != nil }, set: { isShown in
            guard !isShown else { return }
            libraryVM.removalFailure = nil
            watchlistVM.removalFailure = nil
        })
    }

    private func setGenre(_ genre: String?) {
        if watchlistVM.selectedList == nil {
            libraryVM.selectedGenre = genre
        } else {
            watchlistVM.selectedGenre = genre
        }
    }

    // MARK: - Focus

    /// Where focus enters the grid: the poster it last left, or the first.
    private func entryPoint(_ titles: [LibraryItem]) -> LibraryFocus {
        guard let first = titles.first else { return .emptyAction }
        guard let lastPoster, titles.contains(where: { $0.id == lastPoster }) else { return .poster(first.id) }
        return .poster(lastPoster)
    }

    private func focusMoved(to target: LibraryFocus?) {
        switch target {
        case .poster(let id):
            lastPoster = id
        // Selection follows focus, so moving through the sidebar changes the
        // grid beside it with no separate click.
        case .section(let type) where !isCovered:
            watchlistVM.selectedListID = nil
            libraryVM.typeFilter = type
        case .list(let id) where !isCovered:
            watchlistVM.selectedListID = id
        default:
            break
        }
    }

    /// When the title focus was on goes, the one after it takes its place.
    private func titlesChanged(from old: [String], to new: [String]) {
        guard let gone = lastPoster, !new.contains(gone), let i = old.firstIndex(of: gone) else { return }
        lastPoster = new.isEmpty ? nil : new[min(i, new.count - 1)]
    }

    /// Runs when the screen over this page has closed.
    private func uncovered() {
        returnFocus()
        // Selection follows focus again once focus has settled.
        DispatchQueue.main.async { isCovered = false }
    }

    /// Puts focus back in the grid if what it was on has gone. tvOS returns to
    /// a control that is still there by itself. When it is not, tvOS picks one,
    /// which can be All Titles, or nothing at all.
    private func returnFocus() {
        let list = watchlistVM.selectedList
        let page = libraryVM.page(for: list, genre: list == nil ? libraryVM.selectedGenre
                                                                : watchlistVM.selectedGenre)
        switch focus {
        case .poster(let id) where page.titles.contains(where: { $0.id == id }): break
        case .list(let id) where id == list?.id: break
        case .section(let type) where list == nil && type == libraryVM.typeFilter: break
        case .emptyAction where page.titles.isEmpty: break
        case .addTitles, .rename, .delete, .sort, .newList: break
        default: focus = entryPoint(page.titles)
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

    // MARK: - Actions

    private func open(_ item: LibraryItem) {
        isCovered = true
        openTitle = item
    }

    private func addTitles() {
        isCovered = true
        showAddTitles = true
    }

    private func askForListName() {
        var isMade = false
        prompt = TextPrompt(placeholder: "Name for the new list", onDone: { name in
            guard let list = watchlistVM.createList(named: name) else { return }
            watchlistVM.selectedListID = list.id
            isMade = true
        }, onClosed: {
            // On to Add Titles: an empty list is not much use to anyone.
            if isMade { focus = .emptyAction }
        })
    }

    private func askForNewName(_ list: Watchlist) {
        prompt = TextPrompt(placeholder: "Name for the list", text: list.name,
                            onDone: { watchlistVM.rename(list, to: $0) })
    }

    private func delete(_ list: Watchlist) {
        watchlistVM.remove(list)
        // Its buttons have gone, and the grid now shows the library.
        DispatchQueue.main.async { focus = .section(libraryVM.typeFilter) }
    }
}

/// What the sidebar and the buttons above the grid can do with watchlists.
/// The page owns the screens and the alerts these open.
struct WatchlistActions {
    let newList: () -> Void
    let addTitles: () -> Void
    let rename: (Watchlist) -> Void
    let delete: (Watchlist) -> Void
}
