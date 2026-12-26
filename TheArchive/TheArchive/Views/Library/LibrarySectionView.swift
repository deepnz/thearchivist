import SwiftUI

/// One section of the Library page: its name and buttons, its genre pills, and
/// its posters.
struct LibrarySectionView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var factsVM: FactsViewModel

    let title: String
    /// The watchlist showing, or nil for a section of the library.
    let list: Watchlist?
    let page: LibraryPage
    @Binding var genre: String?

    let focus: FocusState<LibraryFocus?>.Binding
    /// Where focus enters: the poster it last left, or the first.
    let entryPoint: LibraryFocus

    let actions: WatchlistActions
    let openTitle: (LibraryItem) -> Void
    let openSearch: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Everything here acts on a click, so it has a row to itself. The
            // pills below apply on focus: beside them, a button could only be
            // reached by passing over every genre and applying the last.
            // Moving up into a list's buttons lands on Add Titles. Left to
            // geometry it landed on Delete. The library's own sections have no
            // such button and get no default: with one, moving right from All
            // Titles, which is level with this row, went to Sort.
            titleRow
                .defaultFocus(focus, .addTitles, priority: .userInitiated)
                .focusSection()

            // Genre pills, their own focus section so moving down from the
            // buttons enters the row rather than jumping past it to the grid.
            if !page.genres.isEmpty {
                GenrePillsView(genres: page.genres, selected: $genre)
                    .padding(.vertical, 10)
                    .focusSection()
            }

            if let notice {
                banner(notice)
            }

            // Grid
            if libraryVM.isLoading {
                Spacer()
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(ArchiveTheme.accent)
                Spacer()
            } else if page.titles.isEmpty {
                emptyState
                    .focusSection()
            } else {
                grid
                    .focusSection()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Coming down from the tab bar or across from the sidebar lands on the
        // posters. Left to geometry, it landed on whichever button or genre
        // sat level with where focus came from.
        .focusSection()
        .defaultFocus(focus, entryPoint, priority: .userInitiated)
    }

    private var grid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: ArchiveGrid.columns, alignment: .leading,
                          spacing: ArchiveGrid.rowSpacing) {
                    ForEach(page.titles) { item in
                        Button { openTitle(item) } label: {
                            PosterCardView(item: item, facts: factsVM[item])
                        }
                        .buttonStyle(ArchivePosterButtonStyle())
                        .focused(focus, equals: .poster(item.id))
                    }
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 30)
            }
            // Back first returns to the top of a long grid, then leaves it for
            // the tab bar. From the last of a few hundred titles, the tab bar
            // was otherwise one press per row away.
            .onExitCommand(perform: isBelowFirstRows ? { returnToTop(proxy) } : nil)
        }
        // A section opens at its first title, not at the scroll position the
        // previous one was left in.
        .id(list?.id ?? title)
    }

    /// Whether focus is on a poster that is off the screen when the grid is at
    /// its top, which shows two rows of five.
    private var isBelowFirstRows: Bool {
        guard case .poster(let id) = focus.wrappedValue else { return false }
        return !page.titles.prefix(10).contains { $0.id == id }
    }

    private func returnToTop(_ proxy: ScrollViewProxy) {
        guard let first = page.titles.first else { return }
        proxy.scrollTo(first.id, anchor: .bottom)
        // Focus can only move to a card that exists, and a lazy grid makes the
        // first one once it is back in view.
        DispatchQueue.main.async { focus.wrappedValue = .poster(first.id) }
    }

    // MARK: - Title row

    /// The same for every button in the row. Icons differ in height, and made
    /// Delete taller than its neighbours.
    private static let buttonHeight: CGFloat = 48

    private var titleRow: some View {
        HStack(spacing: 14) {
            Text(title)
                .font(ArchiveTheme.titleFont(size: 44))
                .foregroundColor(ArchiveTheme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 40)

            // Fixed, so a long list name truncates before the buttons do, and
            // spaced so that a focused one grows without touching the next.
            HStack(spacing: 20) {
                if let list {
                    listAction("Add Titles", icon: "plus", action: actions.addTitles)
                        .focused(focus, equals: .addTitles)
                    listAction("Rename", icon: "pencil") { actions.rename(list) }
                        .focused(focus, equals: .rename)
                        .accessibilityLabel("Rename \(list.name)")
                    // Deleting keeps its confirmation, and uses the crimson
                    // accent so it reads as destructive without shouting.
                    listAction("Delete", icon: "trash", tint: ArchiveTheme.accent2Text) {
                        actions.delete(list)
                    }
                    .focused(focus, equals: .delete)
                    .accessibilityLabel("Delete \(list.name)")
                }
                if !page.titles.isEmpty || libraryVM.filter.isActive {
                    filterMenu
                        .focused(focus, equals: .filter)
                }
                if !page.titles.isEmpty {
                    sortMenu
                        .focused(focus, equals: .sort)
                }
            }
            .fixedSize()
        }
        .padding(.leading, 40)
        // Ends where the last column of posters does.
        .padding(.trailing, 64)
        // Level with the sidebar's first row.
        .padding(.top, 16)
        .padding(.bottom, 6)
    }

    private func listAction(_ title: String, icon: String,
                            tint: Color = ArchiveTheme.accent,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Not a Label: that lines the word up with the icon, and the taller
            // trash can pushed "Delete" below the words beside it.
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .accessibilityHidden(true)
                Text(title)
            }
            .font(ArchiveTheme.captionFont())
            .foregroundColor(tint)
            .padding(.horizontal, 18)
            .frame(height: Self.buttonHeight)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(ArchiveTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(ArchiveFocusButtonStyle())
    }

    /// Drives the grid order. It carries the same border and focus treatment
    /// as the genre pills, and names the current order so it is readable
    /// without opening the menu. The menu checks it too.
    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $libraryVM.sortOrder) {
                ForEach(SortOrder.allCases, id: \.self) { Text($0.title) }
            }
        } label: {
            menuLabel(libraryVM.sortOrder.shortTitle, icon: "arrow.up.arrow.down")
        }
        .buttonStyle(ArchiveFocusButtonStyle())
        .accessibilityLabel("Sort by \(libraryVM.sortOrder.title)")
    }

    /// Narrows the grid by what genres do not cover. It says what is applied,
    /// in gold, as the titles it hides are otherwise easy to miss.
    private var filterMenu: some View {
        Menu {
            if libraryVM.filter.isActive {
                Button("Show Everything") { libraryVM.filter = LibraryFilter() }
            }
            choice("Watched", $libraryVM.filter.watched, LibraryFilter.Watched.allCases, \.title)
            choice("Format", $libraryVM.filter.format, LibraryFilter.Format.allCases, \.title)
            choice("Length", $libraryVM.filter.length, LibraryFilter.Length.allCases, \.title)
            choice("Decade", $libraryVM.filter.decade, page.decades, LibraryFilter.name(ofDecade:))
        } label: {
            menuLabel(libraryVM.filter.summary?.uppercased() ?? "FILTER", icon: "line.3.horizontal.decrease",
                      isActive: libraryVM.filter.isActive)
        }
        .buttonStyle(ArchiveFocusButtonStyle())
        .accessibilityLabel(libraryVM.filter.summary.map { "Filter: \($0)" } ?? "Filter")
    }

    private func choice<Value: Hashable>(_ title: String, _ selection: Binding<Value?>, _ values: [Value],
                                         _ name: @escaping (Value) -> String) -> some View {
        Picker(title, selection: selection) {
            Text("Any").tag(Value?.none)
            ForEach(values, id: \.self) { Text(name($0)).tag(Value?.some($0)) }
        }
        .pickerStyle(.menu)
    }

    private func menuLabel(_ text: String, icon: String, isActive: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18))
            Text(text)
                .font(ArchiveTheme.captionFont())
                .kerning(2)
                .lineLimit(1)
        }
        .foregroundColor(isActive ? ArchiveTheme.accent : ArchiveTheme.textMuted)
        .padding(.horizontal, 22)
        .frame(height: Self.buttonHeight)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(isActive ? ArchiveTheme.accent.opacity(0.7) : ArchiveTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Messages

    /// What to know about saving, if anything is in its way.
    private var notice: (text: String, icon: String)? {
        if libraryVM.isOffline {
            return ("Offline. Changes are saved once you’re connected again.", "wifi.slash")
        }
        if !libraryVM.unsavedIDs.isEmpty || !watchlistVM.unsavedIDs.isEmpty {
            return ("Some changes are not saved to iCloud yet.", "icloud.slash")
        }
        return nil
    }

    private func banner(_ notice: (text: String, icon: String)) -> some View {
        HStack(spacing: 12) {
            Image(systemName: notice.icon)
            Text(notice.text)
                .font(ArchiveTheme.captionFont())
        }
        .foregroundColor(ArchiveTheme.textMuted)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(ArchiveTheme.surface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(ArchiveTheme.border), alignment: .bottom)
        .accessibilityElement(children: .combine)
    }

    // A failed load must not render as an empty library: that tells people
    // their titles are gone when the fetch simply did not succeed.
    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            if let loadError = libraryVM.loadError {
                emptyMessage("Couldn’t load your library", loadError)
                Text("Your titles are safe. This is only a loading problem.")
                    .font(ArchiveTheme.calloutFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                emptyButton("Try Again", icon: "arrow.clockwise", action: libraryVM.reload)
            } else if page.isNarrowed {
                emptyMessage("Nothing matches the filter", "The titles are still here, just not shown.")
                emptyButton("Show Everything", icon: "line.3.horizontal.decrease") {
                    libraryVM.filter = LibraryFilter()
                }
            } else if list != nil {
                emptyMessage("Nothing on this list yet", "Pick some titles from your library.")
                emptyButton("Add Titles", icon: "plus", action: actions.addTitles)
            } else {
                // Library is the landing page, so a new library needs a way
                // on to Search from here. A library of films still has an
                // empty TV Shows section, and "nothing here yet" there would
                // read as though the films had gone.
                if libraryVM.typeFilter == .wanted {
                    emptyMessage("Nothing wanted yet",
                                 "Find a title in Search and choose Want It. Its price shows here, and turns gold when it drops.")
                } else if libraryVM.items.isEmpty {
                    emptyMessage("Nothing here yet", "Search Apple TV to add your first title.")
                } else {
                    emptyMessage("No \(libraryVM.typeFilter.noun) yet", "Search Apple TV to add one.")
                }
                emptyButton("Search Apple TV", icon: "magnifyingglass", action: openSearch)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func emptyMessage(_ title: String, _ detail: String) -> some View {
        Text(title)
            .font(ArchiveTheme.titleFont(size: 40))
            .foregroundColor(ArchiveTheme.textPrimary)
        Text(detail)
            .font(ArchiveTheme.calloutFont())
            .foregroundColor(ArchiveTheme.textMuted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 900)
    }

    private func emptyButton(_ title: String, icon: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ArchiveButtonLabel(title: title, systemImage: icon, isFilled: true)
        }
        .buttonStyle(.archiveLabel(isFilled: true))
        .focused(focus, equals: .emptyAction)
        .padding(.top, 12)
    }
}
