import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel

    /// Focus targets in the toolbar. tvOS moves focus to whichever control is
    /// horizontally nearest, so coming down from the tab bar used to land on
    /// Sort on the right rather than the type filter on the left.
    private enum ToolbarFocus: Hashable { case typeFilter }
    @FocusState private var toolbarFocus: ToolbarFocus?
    @Namespace private var libraryFocus

    /// Which type option has focus. The filter applies on focus, so moving
    /// across All / Films / Series updates the grid with no separate click.
    @FocusState private var focusedType: TypeFilter?
    @Environment(\.scenePhase) private var scenePhase

    /// Entry point for the poster grid.
    @Namespace private var gridFocus

    private let columns = [GridItem(.adaptive(minimum: 220), spacing: 16)]

    var body: some View {
        // Filtered and sorted once per render. This was a computed property
        // read in four places below, each one filtering and sorting the whole
        // library again with locale-aware string comparison.
        let items = libraryVM.filteredItems

        NavigationStack {
            ZStack(alignment: .top) {
                ArchiveTheme.background.ignoresSafeArea()

                // The scorecard sits in the empty space to the left of the
                // system tab bar, which is centred and leaves both flanks
                // unused. It is not focusable, so occupying that band costs
                // nothing in navigation.
                statsBar(for: items)
                    .padding(.leading, 60)
                    .offset(y: -118)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .allowsHitTesting(false)

                // Wordmark balances the scorecard in the matching empty band on
                // the right of the tab bar. Also not focusable.
                ArchiveWordmark()
                    .padding(.trailing, 60)
                    .offset(y: -106)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .allowsHitTesting(false)

                VStack(spacing: 0) {
                    // Toolbar. The left and right groups are separate focus
                    // sections (applied inside), so coming down from the tab
                    // bar lands on the type filter rather than whichever
                    // control happens to be horizontally nearest.
                    toolbar
                        .focusSection()

                    // Genre pills, their own focus section so moving down from
                    // the toolbar enters the row from the left rather than
                    // jumping to whichever pill happens to line up.
                    GenrePillsView(genres: libraryVM.computedGenrePills,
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
                    } else if items.isEmpty {
                        emptyState
                    } else {
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 24) {
                                ForEach(Array(items.enumerated()),
                                        id: \.element.id) { index, item in
                                    NavigationLink(value: item) {
                                        PosterCardView(item: item)
                                    }
                                    .buttonStyle(.plain)
                                    // First card is the grid's entry point, so
                                    // coming down from the pills lands there
                                    // rather than on whichever card is nearest.
                                    .prefersDefaultFocus(index == 0, in: gridFocus)
                                }
                            }
                            .padding(40)
                            .focusScope(gridFocus)
                        }
                        .focusSection()
                    }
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
        }
    }

    /// Puts focus on the active type filter. Deferred a runloop turn because
    /// the focusable views do not exist yet when onAppear fires.
    private func focusTypeFilter() {
        DispatchQueue.main.async { focusedType = libraryVM.typeFilter }
    }

    // MARK: - Subviews

    private var toolbar: some View {
        HStack(spacing: 20) {
            // Type segmented control
            // Separate buttons rather than a segmented Picker: the segmented
            // style crams its options together and cannot be spaced, and its
            // tvOS focus treatment does not match the rest of the app.
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) {
                    typeButton("All", .all)
                        .prefersDefaultFocus(in: libraryFocus)
                    typeButton("Films", .film)
                    typeButton("Series", .series)
                }
                .focusSection()
                .focused($toolbarFocus, equals: .typeFilter)
                .onChange(of: focusedType) { _, filter in
                    guard let filter else { return }
                    libraryVM.typeFilter = filter
                    // Switching type rebuilds the genre list, so a genre that
                    // no longer exists would filter the grid down to nothing
                    // with no visible pill to clear it.
                    if let genre = libraryVM.selectedGenre,
                       !libraryVM.computedGenrePills.contains(genre) {
                        libraryVM.selectedGenre = nil
                    }
                }
            }

            Spacer()

            // Sort lives in its own focus section. Without this the whole row
            // is one target and tvOS jumps straight to it from the tab bar;
            // sectioned, focus only crosses here after moving right through
            // the filters.
            HStack(spacing: 14) {
                // Sort drives the grid order. It carries the same border and
                // focus treatment as the filters, and names the current order
                // so it is readable without opening the menu.
                Menu {
                Button("A–Z") { libraryVM.sortOrder = .az }
                Button("Z–A") { libraryVM.sortOrder = .za }
                Button("Year: Newest") { libraryVM.sortOrder = .yearNewest }
                Button("Year: Oldest") { libraryVM.sortOrder = .yearOldest }
                Button("Newest Added") { libraryVM.sortOrder = .newestAdded }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 16))
                    Text(sortLabel)
                        .font(ArchiveTheme.monoFont(size: 18))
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
            .focusSection()
        }
        .padding(.horizontal, 40)
        // Extra headroom so the filter row clears the scorecard overlaid above
        // it rather than crowding directly underneath.
        .padding(.top, 52)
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
                .font(ArchiveTheme.monoFont(size: 18))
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

    /// Scorecard: large Playfair italic numerals over letterspaced Courier
    /// labels, separated by a thin rule. Playfair Display is the display face
    /// used for titles throughout, so the counts read as part of the same set
    /// rather than as UI chrome.
    private func statsBar(for items: [LibraryItem]) -> some View {
        let films = items.lazy.filter { $0.type == .film }.count
        return HStack(spacing: 40) {
            statItem(value: films, label: "FILMS")

            Rectangle()
                .fill(ArchiveTheme.border)
                .frame(width: 1, height: 84)

            statItem(value: items.count - films, label: "SERIES")
        }
    }

    private func statItem(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(value))
                .font(ArchiveTheme.titleFont(size: 92))
                .foregroundColor(ArchiveTheme.accent)
            Text(label)
                .font(ArchiveTheme.monoFont(size: 17))
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label.lowercased())")
    }

    private var offlineBanner: some View {
        HStack {
            Image(systemName: "wifi.slash")
            Text("Offline — changes will sync when connected")
                .font(ArchiveTheme.monoFont(size: 13))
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
                    .font(ArchiveTheme.monoFont(size: 14))
                    .foregroundColor(ArchiveTheme.textMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 900)
                Text("YOUR TITLES ARE SAFE — THIS IS A LOADING PROBLEM")
                    .font(ArchiveTheme.monoFont(size: 12))
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(2)
                    .padding(.top, 4)
            } else {
                Text("Nothing here yet")
                    .font(ArchiveTheme.titleFont(size: 40))
                    .foregroundColor(ArchiveTheme.border)
                Text("Head to Search to add your first title.")
                    .font(ArchiveTheme.monoFont(size: 14))
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(3)
            }
            Spacer()
        }
    }
}
