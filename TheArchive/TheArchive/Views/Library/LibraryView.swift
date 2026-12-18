import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel

    /// Which type option has focus. The filter applies on focus, so moving
    /// across All / Films / Series updates the grid with no separate click.
    @FocusState private var focusedType: TypeFilter?
    @Environment(\.scenePhase) private var scenePhase

    /// Entry point for the poster grid.
    @Namespace private var gridFocus

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ArchiveTheme.background.ignoresSafeArea()

                // The scorecard sits in the empty space to the left of the
                // system tab bar, which is centred and leaves both flanks
                // unused. It is not focusable, so occupying that band costs
                // nothing in navigation.
                statsBar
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
                    } else if libraryVM.filteredItems.isEmpty {
                        emptyState
                    } else {
                        ScrollView {
                            LazyVGrid(columns: ArchiveGrid.columns,
                                      spacing: ArchiveGrid.rowSpacing) {
                                ForEach(Array(libraryVM.filteredItems.enumerated()),
                                        id: \.element.id) { index, item in
                                    NavigationLink(value: item) {
                                        PosterCardView(item: item)
                                    }
                                    .buttonStyle(ArchivePosterButtonStyle())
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

            // Sort and Account live in their own focus section. Without this
            // the whole row is one target and tvOS jumps straight to them from
            // the tab bar; sectioned, focus only crosses here after moving
            // right through the filters.
            HStack(spacing: 14) {
                // Sort drives the grid order; Account opens sign-out. Both
                // carry the same border and focus treatment as the filters,
                // and Sort names the current order so it is readable without
                // opening the menu.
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
    private var statsBar: some View {
        HStack(spacing: 40) {
            statItem(value: libraryVM.filteredItems.filter { $0.type == .film }.count,
                     label: "FILMS")

            Rectangle()
                .fill(ArchiveTheme.border)
                .frame(width: 1, height: 84)

            statItem(value: libraryVM.filteredItems.filter { $0.type == .series }.count,
                     label: "SERIES")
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
            } else if !libraryVM.items.isEmpty {
                // The library has titles but the type and genre filters
                // exclude all of them. Saying "nothing here yet" sent people
                // to Search to add titles they already own.
                Text("No titles match")
                    .font(ArchiveTheme.titleFont(size: 40))
                    .foregroundColor(ArchiveTheme.textMuted)
                Text("Try another type or genre above.")
                    .font(ArchiveTheme.calloutFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(2)
            } else {
                // Was set in the border colour, 1.3:1 against the background,
                // which made the heading close to invisible.
                Text("Nothing here yet")
                    .font(ArchiveTheme.titleFont(size: 40))
                    .foregroundColor(ArchiveTheme.textMuted)
                Text("Head to Search to add your first title.")
                    .font(ArchiveTheme.calloutFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(2)
            }
            Spacer()
        }
    }
}
