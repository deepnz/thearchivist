import SwiftUI

/// Picker listing every library title not already in the selected list.
/// Choosing one adds it and keeps the sheet open, so several titles can be
/// added in a row without reopening.
struct AddTitlesView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var ck: CloudKitService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            ArchiveTheme.background.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Done sits in the header. At the foot of the grid it was
                // only reachable by scrolling past every candidate title,
                // which in a large library left Menu as the only way out.
                HStack(alignment: .center) {
                    Text("ADD TO \(watchlistVM.selectedList?.name.uppercased() ?? "LIST")")
                        .font(ArchiveTheme.monoFont(size: 22))
                        .foregroundColor(ArchiveTheme.textMuted)
                        .kerning(3)
                        .lineLimit(1)

                    Spacer(minLength: 40)

                    Button { dismiss() } label: {
                        ArchiveFilledLabel(title: "Done")
                    }
                    .buttonStyle(ArchiveFocusButtonStyle(ring: ArchiveTheme.textPrimary,
                                                         cornerRadius: 6))
                }
                .padding(.horizontal, 60)
                .padding(.top, 50)
                .padding(.bottom, 20)
                .focusSection()

                let candidates = libraryVM.items.filter {
                    !(watchlistVM.selectedList?.itemIDs.contains($0.iTunesID) ?? false)
                }

                if candidates.isEmpty {
                    Text(libraryVM.items.isEmpty
                         ? "Your library is empty. Add titles from Search Apple TV first."
                         : "Every title in your library is already in this list.")
                        .font(ArchiveTheme.monoFont(size: 20))
                        .foregroundColor(ArchiveTheme.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: ArchiveGrid.columns, alignment: .leading,
                                  spacing: ArchiveGrid.rowSpacing) {
                            ForEach(candidates) { item in
                                Button { add(item) } label: {
                                    PosterCardView(item: item)
                                }
                                .buttonStyle(ArchivePosterButtonStyle())
                            }
                        }
                        .padding(.horizontal, 60)
                        .padding(.vertical, 20)
                    }
                    .focusSection()
                }
            }
        }
    }

    /// Adds a library title to the selected watchlist and saves the change.
    private func add(_ item: LibraryItem) {
        guard let list = watchlistVM.selectedList,
              let updated = watchlistVM.add(item, to: list) else { return }
        Task { await watchlistVM.save(updated, using: ck) }
    }
}
