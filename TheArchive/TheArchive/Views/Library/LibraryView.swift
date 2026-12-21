import SwiftUI

/// The landing page, holding the library and the watchlists together.
///
/// The sidebar picks what the grid shows: every title, or one watchlist. The
/// type filter, genre pills and sort then apply to whichever is selected, so
/// there is one grid and one set of controls instead of two similar tabs.
struct LibraryView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var ck: CloudKitService

    /// Switches to the Search tab, for the button on an empty library.
    let openSearch: () -> Void

    /// Which type option has focus. The filter applies on focus, so moving
    /// across All / Films / Series updates the grid with no separate click.
    @FocusState private var focusedType: TypeFilter?
    @Environment(\.scenePhase) private var scenePhase

    /// Entry point for the poster grid.
    @Namespace private var gridFocus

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
        // Filtered and sorted once per render, then shared by the scorecard
        // and the grid.
        let titles = libraryVM.visibleItems(in: watchlistVM.selectedList)

        NavigationStack {
            ZStack(alignment: .top) {
                ArchiveTheme.background.ignoresSafeArea()

                header(for: titles)

                // An explicit HStack rather than NavigationSplitView. The split
                // view laid the grid out against the full screen width instead
                // of the detail column, so the first poster column rendered
                // underneath the sidebar. Fixed widths make the geometry
                // unambiguous.
                HStack(spacing: 0) {
                    WatchlistSidebar(onNewList: { showNewList = true },
                                     onAddTitles: { showAddTitles = true },
                                     onRename: beginRename,
                                     onDelete: { listToDelete = $0 })
                        .frame(width: sidebarWidth)
                        .background(ArchiveTheme.surface)

                    Rectangle()
                        .fill(ArchiveTheme.border)
                        .frame(width: 1)

                    content(for: titles)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .navigationDestination(for: LibraryItem.self) { item in
                DetailSheetView(item: item)
            }
            // tvOS otherwise picks whichever focusable view is nearest the point
            // focus came from, which is a genre pill near the centre rather
            // than the left-aligned type filter. Placing focus explicitly makes
            // the entry point deterministic instead of geometric.
            //
            // onAppear fires once; the tab stays alive when you switch away, so
            // returning to it needs the scene-phase hook as well.
            .onAppear { focusTypeFilter() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { focusTypeFilter() }
            }
            .onChange(of: watchlistVM.selectedListID) { _, _ in clearMissingGenre() }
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

    /// Puts focus on the active type filter. Deferred a runloop turn because
    /// the focusable views do not exist yet when onAppear fires.
    private func focusTypeFilter() {
        DispatchQueue.main.async { focusedType = libraryVM.typeFilter }
    }

    /// Changing the type or the list rebuilds the genre pills, so a genre that
    /// is no longer among them would filter the grid down to nothing with no
    /// visible pill to clear it.
    private func clearMissingGenre() {
        if let genre = libraryVM.selectedGenre,
           !libraryVM.genrePills(in: watchlistVM.selectedList).contains(genre) {
            libraryVM.selectedGenre = nil
        }
    }

    // MARK: - Header

    /// Scorecard and wordmark, level with the system tab bar. The tab bar is
    /// centred and leaves both flanks empty, and neither view takes focus, so
    /// using that band costs nothing in navigation.
    private func header(for titles: [LibraryItem]) -> some View {
        HStack {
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

    /// Scorecard: how many films and series the grid is showing, as one small
    /// line. The numerals keep Playfair Display, the display face used for
    /// titles throughout, so the counts read as part of the same set rather
    /// than as UI chrome.
    private func scorecard(for titles: [LibraryItem]) -> some View {
        let films = titles.filter { $0.type == .film }.count
        let series = titles.count - films
        let filmLabel = films == 1 ? "film" : "films"
        return HStack(alignment: .firstTextBaseline, spacing: 16) {
            score(films, filmLabel.uppercased())
            Text("·")
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
            score(series, "SERIES")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(films) \(filmLabel), \(series) series")
    }

    private func score(_ value: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(String(value))
                .font(ArchiveTheme.titleFont(size: 36))
                .foregroundColor(ArchiveTheme.accent)
            Text(label)
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(3)
        }
    }

    // MARK: - Content

    private func content(for titles: [LibraryItem]) -> some View {
        VStack(spacing: 0) {
            // Toolbar. The left and right groups are separate focus sections
            // (applied inside), so coming down from the tab bar lands on the
            // type filter rather than whichever control happens to be
            // horizontally nearest.
            toolbar
                .focusSection()

            // Genre pills, their own focus section so moving down from the
            // toolbar enters the row from the left rather than jumping to
            // whichever pill happens to line up.
            GenrePillsView(genres: libraryVM.genrePills(in: watchlistVM.selectedList),
                           selected: $libraryVM.selectedGenre)
                .padding(.vertical, 10)
                .focusSection()

            // Offline banner
            if libraryVM.isOffline {
                offlineBanner
            }

            // Grid
            if libraryVM.isLoading {
                Spacer()
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(ArchiveTheme.accent)
                Spacer()
            } else if titles.isEmpty {
                emptyState
                    .focusSection()
            } else {
                grid(titles)
                    .focusSection()
            }
        }
    }

    private func grid(_ titles: [LibraryItem]) -> some View {
        ScrollView {
            LazyVGrid(columns: ArchiveGrid.columns, alignment: .leading,
                      spacing: ArchiveGrid.rowSpacing) {
                ForEach(Array(titles.enumerated()), id: \.element.id) { index, item in
                    NavigationLink(value: item) {
                        PosterCardView(item: item)
                    }
                    .buttonStyle(ArchivePosterButtonStyle())
                    // First card is the grid's entry point, so coming down
                    // from the pills lands there rather than on whichever
                    // card is nearest.
                    .prefersDefaultFocus(index == 0, in: gridFocus)
                }
            }
            .padding(40)
            .focusScope(gridFocus)
        }
        // A new list opens at its first title, not at the scroll position the
        // previous one was left in.
        .id(watchlistVM.selectedList?.id)
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 20) {
            // Type segmented control
            // Separate buttons rather than a segmented Picker: the segmented
            // style crams its options together and cannot be spaced, and its
            // tvOS focus treatment does not match the rest of the app.
            HStack(spacing: 18) {
                typeButton("All", .all)
                typeButton("Films", .film)
                typeButton("Series", .series)
            }
            .focusSection()
            // The filter applies on focus, so wherever focus enters this
            // row it must land on the active option. Entering by geometry
            // (moving up from the genre pills, say) landed on whichever
            // option was nearest and silently switched the filter.
            .defaultFocus($focusedType, libraryVM.typeFilter, priority: .userInitiated)
            .onChange(of: focusedType) { _, filter in
                guard let filter else { return }
                libraryVM.typeFilter = filter
                clearMissingGenre()
            }

            Spacer()

            // The watchlist's own actions, then Sort, in their own focus
            // section. Without this the whole row is one target and tvOS jumps
            // straight to them from the tab bar; sectioned, focus only crosses
            // here after moving right through the filters.
            HStack(spacing: 14) {
                if let list = watchlistVM.selectedList {
                    listAction("Add Titles", icon: "plus") { showAddTitles = true }
                    listAction("Rename", icon: "pencil") { beginRename(list) }
                        .accessibilityLabel("Rename \(list.name)")
                    // Deleting keeps its confirmation, and uses the crimson
                    // accent so it reads as destructive without shouting.
                    listAction("Delete", icon: "trash", tint: ArchiveTheme.accent2) {
                        listToDelete = list
                    }
                    .accessibilityLabel("Delete \(list.name)")
                }
                sortMenu
            }
            .focusSection()
        }
        .padding(.horizontal, 40)
        // Level with the sidebar's first row.
        .padding(.top, 20)
        .padding(.bottom, 16)
    }

    /// One option in the type filter. Focus is shown by a gold border rather
    /// than the tvOS default highlight, matching the genre pills below.
    ///
    /// The filter applies on focus, so moving across the options updates the
    /// grid immediately without a separate click.
    @ViewBuilder
    private func typeButton(_ label: String, _ filter: TypeFilter) -> some View {
        let isActive = libraryVM.typeFilter == filter
        Button {
            libraryVM.typeFilter = filter
        } label: {
            Text(label)
                .font(ArchiveTheme.monoFont(size: 20))
                .kerning(2)
                .foregroundColor(isActive ? ArchiveTheme.accent : ArchiveTheme.textMuted)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(isActive ? ArchiveTheme.accent.opacity(0.12) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(isActive ? ArchiveTheme.accent.opacity(0.7) : ArchiveTheme.border,
                                lineWidth: 1)
                )
        }
        .buttonStyle(ArchiveFocusButtonStyle())
        .focused($focusedType, equals: filter)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private func listAction(_ title: String, icon: String,
                            tint: Color = ArchiveTheme.accent,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(ArchiveTheme.monoFont(size: 20))
                .foregroundColor(tint)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(ArchiveTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(ArchiveFocusButtonStyle())
    }

    /// Drives the grid order. It carries the same border and focus treatment
    /// as the filters, and names the current order so it is readable without
    /// opening the menu.
    private var sortMenu: some View {
        Menu {
            Button("A–Z") { libraryVM.sortOrder = .az }
            Button("Z–A") { libraryVM.sortOrder = .za }
            Button("Year: Newest") { libraryVM.sortOrder = .yearNewest }
            Button("Year: Oldest") { libraryVM.sortOrder = .yearOldest }
            Button("Newest Added") { libraryVM.sortOrder = .newestAdded }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 18))
                Text(sortLabel)
                    .font(ArchiveTheme.monoFont(size: 20))
                    .kerning(2)
            }
            .foregroundColor(ArchiveTheme.textMuted)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(ArchiveTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(ArchiveFocusButtonStyle())
        .accessibilityLabel("Sort by \(sortLabel)")
    }

    /// The active sort, named on the button so the current order is visible
    /// without opening the menu.
    private var sortLabel: String {
        switch libraryVM.sortOrder {
        case .az:          return "A–Z"
        case .za:          return "Z–A"
        case .yearNewest:  return "NEWEST"
        case .yearOldest:  return "OLDEST"
        case .newestAdded: return "RECENT"
        }
    }

    // MARK: - Messages

    private var offlineBanner: some View {
        HStack {
            Image(systemName: "wifi.slash")
            Text("Offline — changes will sync when connected")
                .font(ArchiveTheme.captionFont())
        }
        .foregroundColor(ArchiveTheme.textMuted)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(ArchiveTheme.surface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(ArchiveTheme.border), alignment: .bottom)
    }

    // A failed load must not render as an empty library: that tells people
    // their titles are gone when the fetch simply did not succeed.
    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            if let loadError = libraryVM.loadError {
                Text("Couldn't load your library")
                    .font(ArchiveTheme.titleFont(size: 40))
                    .foregroundColor(ArchiveTheme.accent2)
                Text(loadError)
                    .font(ArchiveTheme.calloutFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 900)
                Text("YOUR TITLES ARE SAFE — THIS IS A LOADING PROBLEM")
                    .font(ArchiveTheme.captionFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(2)
                    .padding(.top, 4)
            } else if !LibraryViewModel.scope(libraryVM.items, to: watchlistVM.selectedList).isEmpty {
                // There are titles here, but the type and genre filters
                // exclude all of them. Saying "nothing here yet" sent people
                // to Search to add titles they already own.
                emptyMessage("No titles match", "Try another type or genre above.")
            } else if watchlistVM.selectedList != nil {
                emptyMessage("No titles in this list yet", "Pick some from your library.")
                filledButton("Add Titles", icon: "plus") { showAddTitles = true }
            } else {
                // Library is the landing page, so a new library needs a way
                // on to Search from here.
                emptyMessage("Nothing here yet", "Search Apple TV to add your first title.")
                filledButton("Search Apple TV", icon: "magnifyingglass", action: openSearch)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func emptyMessage(_ title: String, _ detail: String) -> some View {
        Text(title)
            .font(ArchiveTheme.titleFont(size: 40))
            .foregroundColor(ArchiveTheme.textMuted)
        Text(detail)
            .font(ArchiveTheme.calloutFont())
            .foregroundColor(ArchiveTheme.textMuted)
            .kerning(2)
    }

    private func filledButton(_ title: String, icon: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ArchiveFilledLabel(title: title, systemImage: icon)
        }
        .buttonStyle(ArchiveFocusButtonStyle(ring: ArchiveTheme.textPrimary, cornerRadius: 6))
        .padding(.top, 12)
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
