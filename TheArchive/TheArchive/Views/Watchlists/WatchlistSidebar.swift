import SwiftUI

/// The left column of the Library page: every title, then each watchlist.
///
/// Selection follows focus, so moving through the rows changes the grid beside
/// them with no separate click.
struct WatchlistSidebar: View {
    @EnvironmentObject var watchlistVM: WatchlistViewModel

    let onNewList: () -> Void
    let onAddTitles: () -> Void
    let onRename: (Watchlist) -> Void
    let onDelete: (Watchlist) -> Void

    private enum Row: Hashable {
        case allTitles
        case list(String)
        case newList
    }

    @FocusState private var focusedRow: Row?

    /// The row for what the grid is showing.
    private var selectedRow: Row {
        watchlistVM.selectedList.map { Row.list($0.id) } ?? .allTitles
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("All Titles", .allTitles)
                .padding(.top, 16)

            Text("WATCHLISTS")
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(3)
                .padding(.horizontal, 32)
                .padding(.top, 32)
                .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(watchlistVM.watchlists) { list in
                        row(list.name, .list(list.id))
                            .contextMenu {
                                // Add Titles leads: it is the action people
                                // actually want on a list, and tvOS highlights
                                // the first entry when the menu opens.
                                Button("Add Titles") {
                                    watchlistVM.selectedListID = list.id
                                    onAddTitles()
                                }
                                Button("Rename") { onRename(list) }
                                Button("Delete", role: .destructive) { onDelete(list) }
                            }
                    }

                    if watchlistVM.watchlists.isEmpty {
                        Text("Create a list to organize your library.")
                            .font(ArchiveTheme.monoFont(size: 20))
                            .foregroundColor(ArchiveTheme.textMuted)
                            .padding(.horizontal, 32)
                            .padding(.bottom, 12)
                    }

                    newListButton
                }
                .padding(.bottom, 20)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: focusedRow) { _, row in
            if let row { select(row) }
        }
        // Selection follows focus, so focus coming back from the posters must
        // land on the selected row. Without this, moving left from a poster
        // landed on whichever row sat level with it, which switched the grid
        // to a different list mid-browse.
        .focusSection()
        .defaultFocus($focusedRow, selectedRow, priority: .userInitiated)
    }

    private func select(_ row: Row) {
        switch row {
        case .allTitles:    watchlistVM.selectedListID = nil
        case .list(let id): watchlistVM.selectedListID = id
        case .newList:      break
        }
    }

    private func row(_ title: String, _ row: Row) -> some View {
        // A plain Button rather than List selection: outside a split view,
        // List's selection binding does not drive the grid on tvOS.
        let isSelected = row == selectedRow
        return Button { select(row) } label: {
            // Fill and border share one shape and one set of insets, so the
            // selection highlight and the focus ring sit exactly on top of
            // each other. Padding between them left a visible gap.
            Text(title)
                .font(ArchiveTheme.bodyFont(size: 28))
                .lineLimit(1)
                .foregroundColor(isSelected ? ArchiveTheme.accent : ArchiveTheme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isSelected ? ArchiveTheme.accent.opacity(0.12) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(isSelected ? ArchiveTheme.accent.opacity(0.7) : Color.clear,
                                      lineWidth: 1)
                )
        }
        .buttonStyle(ArchiveRowFocusStyle())
        // Spacing lives outside the button so it never appears between the
        // fill and the border.
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
        .focused($focusedRow, equals: row)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var newListButton: some View {
        Button(action: onNewList) {
            Label("New List", systemImage: "plus")
                .font(ArchiveTheme.monoFont(size: 22))
                .foregroundColor(ArchiveTheme.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
        }
        .buttonStyle(ArchiveRowFocusStyle())
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
        .focused($focusedRow, equals: .newList)
    }
}
