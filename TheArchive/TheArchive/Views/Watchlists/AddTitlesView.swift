import SwiftUI

/// Picks titles from the library for a watchlist.
///
/// Every title stays in its place and gets a check when it is on the list, so
/// several can be picked in a row, and a wrong one taken off with a second
/// press. Titles used to leave the grid when chosen, with no sign of where they
/// went and no way back.
struct AddTitlesView: View {
    let listID: String
    /// Closes this and goes on to Search, for a title that is not in the
    /// library yet.
    let openSearch: () -> Void

    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @Environment(\.dismiss) private var dismiss

    private enum Target: Hashable {
        case title(String)
        case search, done
    }

    @FocusState private var focus: Target?
    @State private var hasOpened = false

    init(list: Watchlist, openSearch: @escaping () -> Void) {
        listID = list.id
        self.openSearch = openSearch
    }

    private var list: Watchlist? { watchlistVM.watchlists.first { $0.id == listID } }

    var body: some View {
        let picked = Set(list?.itemIDs ?? [])
        // In the order the library is sorted in, so a title is where it was on
        // the page behind.
        let titles = LibraryViewModel.sort(libraryVM.items, by: libraryVM.sortOrder)

        ZStack {
            ArchiveTheme.background.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                header(count: titles.filter { picked.contains($0.iTunesID) }.count)
                    .focusSection()
                    .defaultFocus($focus, titles.isEmpty ? .search : .done, priority: .userInitiated)

                if titles.isEmpty {
                    Text("Your library is empty. Titles you add from Search can go on this list.")
                        .font(ArchiveTheme.calloutFont())
                        .foregroundColor(ArchiveTheme.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: ArchiveGrid.columns, alignment: .leading,
                                  spacing: ArchiveGrid.rowSpacing) {
                            ForEach(titles) { item in
                                let isPicked = picked.contains(item.iTunesID)
                                Button { toggle(item, isPicked: isPicked) } label: {
                                    PosterCardView(item: item, isPicked: isPicked)
                                }
                                .buttonStyle(ArchivePosterButtonStyle())
                                .focused($focus, equals: .title(item.id))
                                .accessibilityAddTraits(.isToggle)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 30)
                    }
                    .focusSection()
                }
            }
        }
        .onAppear {
            guard !hasOpened else { return }
            hasOpened = true
            let first = titles.first.map { Target.title($0.id) } ?? .search
            DispatchQueue.main.async { focus = first }
        }
    }

    private func toggle(_ item: LibraryItem, isPicked: Bool) {
        if isPicked {
            watchlistVM.take(item.iTunesID, off: listID)
        } else {
            watchlistVM.add(item.iTunesID, to: listID)
        }
    }

    // The buttons sit in the header. At the foot of the grid, Done was only
    // reachable by scrolling past every title.
    private func header(count: Int) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Add to \(list?.name ?? "")")
                    .font(ArchiveTheme.titleFont(size: 44))
                    .foregroundColor(ArchiveTheme.textPrimary)
                    .lineLimit(1)
                Text(count == 1 ? "1 TITLE ON THIS LIST" : "\(String(count)) TITLES ON THIS LIST")
                    .font(ArchiveTheme.captionFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(2)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.2), value: count)
            }

            Spacer(minLength: 40)

            Button(action: openSearch) {
                ArchiveButtonLabel(title: "Search Apple TV", systemImage: "magnifyingglass")
            }
            .buttonStyle(.archiveLabel())
            .focused($focus, equals: .search)

            Button { dismiss() } label: {
                ArchiveButtonLabel(title: "Done", isFilled: true)
            }
            .buttonStyle(.archiveLabel(isFilled: true))
            .focused($focus, equals: .done)
        }
        .padding(.leading, 10)
        // Ends where the last column of posters does.
        .padding(.trailing, 21)
        .padding(.bottom, 10)
    }
}
