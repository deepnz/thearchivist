import SwiftUI

/// One section of the Library page: its name and buttons, its genre pills, and
/// its posters.
struct LibrarySectionView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel

    let title: String
    /// The watchlist showing, or nil for a section of the library.
    let list: Watchlist?
    let page: LibraryPage
    @Binding var genre: String?
    let actions: WatchlistActions
    let openSearch: () -> Void

    private enum Target: Hashable {
        case poster(String)
        case emptyAction
        case addTitles
    }

    @FocusState private var focus: Target?

    /// The poster focus last left, so coming back from the sidebar or the tab
    /// bar picks up there.
    @State private var lastPoster: String? = nil

    /// Where focus enters: that poster, or the first.
    private var entryPoint: Target {
        guard let first = page.titles.first else { return .emptyAction }
        return .poster(lastPoster ?? first.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Everything here acts on a click, so it has a row to itself. The
            // pills below apply on focus: beside them, a button could only be
            // reached by passing over every genre and applying the last.
            // Moving up into a list's buttons lands on Add Titles. Left to
            // geometry it landed on Delete.
            titleRow
                .defaultFocus($focus, .addTitles, priority: .userInitiated)
                .focusSection()

            // Genre pills, their own focus section so moving down from the
            // buttons enters the row rather than jumping past it to the grid.
            if !page.genres.isEmpty {
                GenrePillsView(genres: page.genres, selected: $genre)
                    .padding(.vertical, 10)
                    .focusSection()
            }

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
            } else if page.titles.isEmpty {
                emptyState
                    .focusSection()
            } else {
                grid
                    .focusSection()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: focus) { _, target in
            if case .poster(let id) = target { lastPoster = id }
        }
        .onChange(of: page.titles.map(\.id)) { _, _ in lastPoster = nil }
        // Coming down from the tab bar or across from the sidebar lands on the
        // posters. Left to geometry, it landed on whichever button or genre
        // sat level with where focus came from.
        .focusSection()
        .defaultFocus($focus, entryPoint, priority: .userInitiated)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: ArchiveGrid.columns, alignment: .leading,
                      spacing: ArchiveGrid.rowSpacing) {
                ForEach(page.titles) { item in
                    NavigationLink(value: item) {
                        PosterCardView(item: item)
                    }
                    .buttonStyle(ArchivePosterButtonStyle())
                    .focused($focus, equals: .poster(item.id))
                }
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 30)
        }
        // A section opens at its first title, not at the scroll position the
        // previous one was left in.
        .id(list?.id ?? title)
    }

    // MARK: - Title row

    private var titleRow: some View {
        HStack(spacing: 14) {
            Text(title)
                .font(ArchiveTheme.titleFont(size: 44))
                .foregroundColor(ArchiveTheme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 40)

            // Fixed, so a long list name truncates before the buttons do.
            HStack(spacing: 14) {
                if let list {
                    listAction("Add Titles", icon: "plus", action: actions.addTitles)
                        .focused($focus, equals: .addTitles)
                    listAction("Rename", icon: "pencil") { actions.rename(list) }
                        .accessibilityLabel("Rename \(list.name)")
                    // Deleting keeps its confirmation, and uses the crimson
                    // accent so it reads as destructive without shouting.
                    listAction("Delete", icon: "trash", tint: ArchiveTheme.accent2) {
                        actions.delete(list)
                    }
                    .accessibilityLabel("Delete \(list.name)")
                }
                sortMenu
            }
            .fixedSize()
        }
        .padding(.horizontal, 40)
        // Level with the sidebar's first row.
        .padding(.top, 16)
        .padding(.bottom, 6)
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
    /// as the genre pills, and names the current order so it is readable
    /// without opening the menu.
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
            } else if list != nil {
                emptyMessage("No titles in this list yet", "Pick some from your library.")
                emptyButton("Add Titles", icon: "plus", action: actions.addTitles)
            } else {
                // Library is the landing page, so a new library needs a way
                // on to Search from here. A library of films still has an
                // empty TV Shows section, and "nothing here yet" there would
                // read as though the films had gone.
                if libraryVM.items.isEmpty {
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
            .foregroundColor(ArchiveTheme.textMuted)
        Text(detail)
            .font(ArchiveTheme.calloutFont())
            .foregroundColor(ArchiveTheme.textMuted)
            .kerning(2)
    }

    private func emptyButton(_ title: String, icon: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ArchiveFilledLabel(title: title, systemImage: icon)
        }
        .buttonStyle(ArchiveFocusButtonStyle(ring: ArchiveTheme.textPrimary, cornerRadius: 6))
        .focused($focus, equals: .emptyAction)
        .padding(.top, 12)
    }
}
