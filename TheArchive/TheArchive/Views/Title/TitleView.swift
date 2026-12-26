import Accessibility
import SwiftUI
import UIKit

/// What can have focus on a title's page.
enum TitleFocus: Hashable {
    case openInAppleTV, watched, prices
    case trailer
    /// A series, a show or a person, by its set's ID.
    case link(String)
    case genre(String), addGenre
    case library, wanted, copy, list(String), newList, tryAgain
}

/// A title's page: what it is on the left, where it is filed on the right.
///
/// One page for a search result and for a title in the library, so adding,
/// choosing watchlists and removing work the same from both. It covers the
/// screen, and Back returns to the poster it was opened from.
struct TitleView: View {

    /// Where the page was opened, which decides where focus starts.
    enum Origin {
        case library
        /// From Search, with the watchlist someone set out to add to, if they
        /// came from one.
        case search(listID: String?)
    }

    let title: iTunesResult
    let origin: Origin

    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var searchVM: SearchViewModel
    @EnvironmentObject var factsVM: FactsViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @FocusState private var focus: TitleFocus?
    @State private var hasOpened = false

    /// What the last press did. It takes the place of the hint for the control
    /// pressed, until focus moves on.
    @State private var outcome: (focus: TitleFocus, text: String)? = nil

    /// The description and the like, for a title opened from the library, which
    /// does not keep them. A search result comes with its own.
    @State private var details: iTunesResult? = nil

    /// The price, the formats, and who made it. Filled in once the page is open,
    /// and known at once for a title that has been looked up before.
    @State private var facts: TitleFacts? = nil

    /// The page over this one.
    private enum Cover: Identifiable, Hashable {
        case prices, copy, trailer(URL)
        case set(CollectionSet.Kind, name: String)

        var id: Self { self }
    }
    @State private var cover: Cover? = nil

    @State private var prompt: TextPrompt? = nil
    @State private var asksToRemove = false
    @State private var showOpenError = false

    private var actions: TitleActions {
        TitleActions(title: title, library: libraryVM, watchlists: watchlistVM)
    }

    /// As large as leaves room for three rows of facts under a film's poster.
    private let posterWidth: CGFloat = 420

    var body: some View {
        let actions = actions
        let item = actions.item

        ZStack {
            ArchiveTheme.background.ignoresSafeArea()

            HStack(alignment: .top, spacing: 56) {
                particulars(item)
                    .frame(width: posterWidth, alignment: .leading)

                story(item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .focusSection()
                    .defaultFocus($focus, .openInAppleTV, priority: .userInitiated)

                TitlePanel(actions: actions,
                           focus: $focus,
                           note: note,
                           isOutcome: outcome?.focus == focus && outcome != nil,
                           isUnsaved: isUnsaved,
                           onLibrary: pressLibrary,
                           onWanted: pressWanted,
                           onCopy: { cover = .copy },
                           onList: { report(actions.toggle($0), at: .list($0.id)) },
                           onNewList: askForListName,
                           onTryAgain: tryAgain)
                    .frame(width: 430)
                    .focusSection()
                    // Not the library button once the title is in there: that
                    // one removes it.
                    .defaultFocus($focus, item == nil || actions.isWanted ? .library : firstListRow, priority: .userInitiated)
            }
            .padding(.vertical, 12)
        }
        .textPrompt($prompt)
        // Once only, and a turn later: the controls do not exist yet when
        // onAppear fires.
        .onAppear {
            guard !hasOpened else { return }
            hasOpened = true
            let start = startingFocus
            DispatchQueue.main.async { focus = start }
        }
        .task {
            if case .library = origin { details = await searchVM.details(of: title.id) }
            facts = await factsVM.details(of: details ?? title)
        }
        .fullScreenCover(item: $cover) { cover in
            switch cover {
            case .prices: PricesView(title: title, facts: known)
            case .copy: CopyView(title: title)
            case .trailer(let url): TrailerView(url: url)
            case .set(let kind, let name): SetView(kind: kind, name: name)
            }
        }
        .alert(actions.isWanted ? "Take off Wanted?" : "Remove from Library?", isPresented: $asksToRemove) {
            Button("Remove", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(actions.removalQuestion)
        }
        .alert("Could not open the Apple TV app.", isPresented: $showOpenError) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: - Focus

    /// From Search, the first press files the title: in the library, or on the
    /// list someone came from. From the Library, it plays.
    private var startingFocus: TitleFocus {
        guard case .search(let listID) = origin else { return .openInAppleTV }
        if let listID, watchlistVM.watchlists.contains(where: { $0.id == listID }) { return .list(listID) }
        return actions.item == nil ? .library : firstListRow
    }

    private var firstListRow: TitleFocus {
        watchlistVM.watchlists.first.map { .list($0.id) } ?? .newList
    }

    /// The line under the watchlists: what the last press did, or what the next
    /// one will do.
    private var note: String {
        if let outcome, outcome.focus == focus { return outcome.text }
        switch focus {
        case .library: return actions.libraryHint
        case .wanted: return actions.wantedHint
        case .copy: return "Your stars, discs, what you paid and your notes."
        case .prices: return "Every price it has had, and the price to buy it at."
        case .watched: return actions.watchedHint
        case .newList: return actions.newListHint
        case .list(let id):
            return watchlistVM.watchlists.first { $0.id == id }.map(actions.hint(for:)) ?? ""
        default: return ""
        }
    }

    private var isUnsaved: Bool {
        !libraryVM.unsavedIDs.isEmpty || !watchlistVM.unsavedIDs.isEmpty
    }

    // MARK: - Actions

    private func report(_ text: String, at control: TitleFocus) {
        outcome = (control, text)
        AccessibilityNotification.Announcement(text).post()
    }

    private func pressLibrary() {
        if actions.item == nil || actions.isWanted {
            report(actions.addToLibrary(), at: .library)
        } else {
            asksToRemove = true
        }
    }

    private func pressWanted() {
        // Asked only if there is something to lose by it.
        let isEmpty = watchlistVM.lists(containing: title.id).isEmpty && actions.item?.holding == Holding(isWanted: true)
        if actions.isWanted, !isEmpty {
            asksToRemove = true
        } else if actions.isWanted {
            remove()
        } else {
            report(actions.toggleWanted(), at: .wanted)
        }
    }

    private func remove() {
        let control: TitleFocus = actions.isWanted ? .wanted : .library
        let text = actions.removeFromLibrary()
        if case .library = origin {
            // The poster this page was opened from is gone.
            dismiss()
        } else {
            report(text, at: control)
        }
    }

    private func askForListName() {
        // Focus comes back to New List, with the new row above it.
        prompt = TextPrompt(placeholder: "Name for the new list", onDone: { name in
            if let message = actions.createList(named: name) { report(message, at: .newList) }
        })
    }

    private func askForGenre() {
        prompt = TextPrompt(placeholder: "Name for the genre",
                            onDone: { actions.add(genre: $0, known: Genre.common) })
    }

    private func tryAgain() {
        libraryVM.retryUnsaved()
        watchlistVM.retryUnsaved()
        // This button goes once everything is saved.
        focus = firstListRow
    }

    private func openInAppleTV() {
        // The old videos:// scheme dates from when the iTunes Store was a
        // separate app on tvOS; it no longer resolves, so the button silently
        // did nothing. Movies and TV now live in the Apple TV app, which claims
        // the itunes.apple.com and tv.apple.com domains via associated domains.
        //
        // The store URL below redirects to the modern
        // tv.apple.com/.../umc.cmc.<opaque-id> page. That umc identifier is not
        // derivable from the numeric iTunes ID, so linking by store URL and
        // letting Apple resolve it is the only option that works from the ID
        // the app stores.
        let kind = title.type == .film ? "movie" : "tv-season"
        // The storefront segment has to match the one the ID came from: a US
        // id is meaningless in the German store, so a hardcoded "/us/" sent
        // non-US users to a page that does not exist.
        let region = Storefront.deepLinkRegion
        let candidates = [
            "https://itunes.apple.com/\(region)/\(kind)/id\(title.id)",
            "https://tv.apple.com/\(region)/\(kind)/id\(title.id)",
        ].compactMap(URL.init(string:))

        Task {
            for url in candidates {
                if await UIApplication.shared.open(url) { return }
            }
            showOpenError = true
        }
    }

    // MARK: - Particulars

    /// The poster, with the facts about the title beneath it.
    private func particulars(_ item: LibraryItem?) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            // TV artwork is square. Here there is room to show it that way.
            PosterImage(artworkURL: title.artworkURL, title: title.title,
                        size: CGSize(width: posterWidth, height: title.type == .film ? posterWidth * 1.5 : posterWidth))
                .overlay(Rectangle().stroke(ArchiveTheme.border, lineWidth: 1))
                .accessibilityHidden(true)

            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 18) {
                GridRow {
                    fact("TYPE", title.type == .film ? "Film" : "TV Show")
                    if title.year > 0 { fact("YEAR", title.yearText) }
                }
                ratingAndLength(of: title)
                if let item {
                    GridRow {
                        fact("ADDED", item.dateAdded.formatted(.dateTime.day().month(.abbreviated).year()))
                            .gridCellColumns(2)
                    }
                }
                // Last, as they arrive once the page is open.
                if let details { ratingAndLength(of: details) }
            }
        }
    }

    @ViewBuilder
    private func ratingAndLength(of title: iTunesResult) -> some View {
        if title.rating != nil || title.length != nil {
            GridRow {
                if let rating = title.rating { fact("RATED", rating) }
                if let length = title.length { fact("LENGTH", length) }
            }
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(3)
            Text(value)
                .font(ArchiveTheme.bodyFont(size: 25))
                .foregroundColor(ArchiveTheme.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Story

    private func story(_ item: LibraryItem?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BarbershopStripe()
            slate(item)
                .padding(.top, 16)
            Text(title.name)
                .font(ArchiveTheme.titleFont(size: 52))
                .foregroundColor(ArchiveTheme.textPrimary)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .padding(.top, 6)
                .accessibilityAddTraits(.isHeader)
            if let season = title.season {
                Text(season)
                    .font(ArchiveTheme.bodyFont(size: 28))
                    .foregroundColor(ArchiveTheme.accent)
                    .padding(.top, 2)
            }
            Rectangle()
                .fill(ArchiveTheme.accent)
                .frame(width: 64, height: 2)
                .padding(.top, 16)

            // It takes up its place before anything is known, so nothing below
            // moves when it is.
            FactsLine(facts: known, isWorthBuying: item?.isWorthBuying(known) == true) { cover = .prices }
                .focused($focus, equals: .prices)
                .padding(.top, 14)
                .padding(.leading, -12)

            if let synopsis = title.synopsis {
                description(synopsis)
                    .padding(.top, 24)
                    .layoutPriority(-1)
            }

            // Far enough apart for the one in focus to grow.
            HStack(spacing: 24) {
                Button(action: openInAppleTV) {
                    // One filled button on the page: the thing to do next.
                    ArchiveButtonLabel(title: "Open in Apple TV", isFilled: item != nil, expands: true)
                }
                .buttonStyle(.archiveLabel(isFilled: item != nil))
                .focused($focus, equals: .openInAppleTV)

                Button { report(actions.toggleWatched(), at: .watched) } label: {
                    ArchiveButtonLabel(title: item?.watched == true ? "Watched" : "Mark Watched",
                                       systemImage: item?.watched == true ? "eye.fill" : "eye",
                                       expands: true)
                }
                .buttonStyle(.archiveLabel())
                .focused($focus, equals: .watched)
                .accessibilityAddTraits(.isToggle)
                .accessibilityHint(actions.watchedHint)
            }
            .padding(.top, 30)

            links
                .padding(.top, 22)

            // A title is tagged once it is in the library, where the genres
            // sort it. Until then they only take up their place, so nothing
            // above them moves when they appear.
            genres(of: item)
                .padding(.top, 32)
                .opacity(item == nil ? 0 : 1)
                .disabled(item == nil)
                .accessibilityHidden(item == nil)

            // Below the controls, which it would push down as it arrives.
            if let synopsis = details?.synopsis {
                description(synopsis)
                    .padding(.top, 32)
                    .layoutPriority(-1)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: item == nil)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: details == nil)
    }

    /// What is known now: what this page asked for, or what was fetched for the
    /// library before, or just the price the store gave with a search result.
    private var known: TitleFacts {
        facts ?? factsVM.facts[title.id] ?? TitleFacts(price: title.price, currency: title.currency)
    }

    /// Where else to go from here: the other seasons, the series, and the people.
    private var links: some View {
        var links: [(kind: CollectionSet.Kind, name: String, label: String)] = []
        if let show = known.showID ?? title.showID { links.append((.show(show), title.name, "All Seasons")) }
        links += known.series.prefix(2).map { (.series($0.id), $0.name, $0.name) }
        links += known.directors.prefix(2).map { (.person($0.id), $0.name, "Dir. \($0.name)") }
        let directors = Set(known.directors.map(\.id))
        links += known.cast.filter { !directors.contains($0.id) }.map { (.person($0.id), $0.name, $0.name) }
        return ScrollView(.horizontal) {
            HStack(spacing: 16) {
                if let trailer = (details ?? title).trailer {
                    Button { cover = .trailer(trailer) } label: {
                        chip("▶ Trailer", tint: ArchiveTheme.accent, isOn: false)
                    }
                    .buttonStyle(ArchiveFocusButtonStyle())
                    .focused($focus, equals: .trailer)
                    .accessibilityLabel("Play the trailer")
                }
                ForEach(links, id: \.kind.id) { link in
                    Button { cover = .set(link.kind, name: link.name) } label: {
                        chip(link.label, tint: ArchiveTheme.textPrimary, isOn: false)
                    }
                    .buttonStyle(ArchiveFocusButtonStyle())
                    .focused($focus, equals: .link(link.kind.id))
                }
            }
            // Room for the one in focus to grow. The row is cut off at its ends,
            // or a long cast would run on behind the panel.
            .padding(10)
        }
        .scrollIndicators(.hidden)
        .frame(height: 62)
        .padding(-10)
        .focusSection()
    }

    /// The store's description. It has no line limit: with a layout priority
    /// below the rest of the column, it gets the height they leave, and is cut
    /// off only where the page ends.
    private func description(_ text: String) -> some View {
        Text(text)
            .font(ArchiveTheme.bodyFont(size: ArchiveTheme.calloutSize))
            .foregroundColor(ArchiveTheme.textPrimary.opacity(0.85))
            .lineSpacing(6)
    }

    /// The title's catalogue number, stamped in when it gets one.
    private func slate(_ item: LibraryItem?) -> some View {
        let label = item.map { $0.holding.isWanted ? "WANTED · \($0.catalogLabel)" : $0.catalogLabel } ?? "NOT IN YOUR LIBRARY"
        return HStack(spacing: 12) {
            Text("▶")
                .font(.system(size: 16))
                .foregroundColor(ArchiveTheme.accent2Text)
                .accessibilityHidden(true)
            Text(label)
                .font(ArchiveTheme.monoFont(size: 24))
                .fontWeight(item == nil ? .regular : .bold)
                .foregroundColor(item == nil ? ArchiveTheme.textMuted : ArchiveTheme.accent)
                .kerning(3)
                .id(label)
                .transition(.asymmetric(insertion: .scale(scale: 1.6, anchor: .leading).combined(with: .opacity),
                                        removal: .identity))
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.35), value: label)
    }

    private func genres(of item: LibraryItem?) -> some View {
        let chosen = item?.genres ?? title.tags
        return VStack(alignment: .leading, spacing: 14) {
            PerforationStrip()
                .padding(.bottom, 12)
            Text("GENRES")
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(3)
            FlowLayout(spacing: 12) {
                ForEach(Genre.common + chosen.filter { !Genre.common.contains($0) }, id: \.self) { genre in
                    let isOn = chosen.contains(genre)
                    Button { actions.toggle(genre: genre) } label: {
                        chip(genre, tint: isOn ? ArchiveTheme.accent : ArchiveTheme.textMuted, isOn: isOn)
                    }
                    .buttonStyle(ArchiveFocusButtonStyle())
                    .focused($focus, equals: .genre(genre))
                    .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
                }
                Button(action: askForGenre) {
                    chip("＋ Add Genre", tint: ArchiveTheme.accent, isOn: false)
                }
                .buttonStyle(ArchiveFocusButtonStyle())
                .focused($focus, equals: .addGenre)
                .accessibilityLabel("Add genre")
            }
        }
        // Down from either button enters the row at its start.
        .focusSection()
    }

    private func chip(_ text: String, tint: Color, isOn: Bool) -> some View {
        Text(text)
            .font(ArchiveTheme.captionFont())
            .foregroundColor(tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(isOn ? tint.opacity(0.14) : .clear)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(isOn ? tint.opacity(0.8) : ArchiveTheme.border, lineWidth: 1)
            )
    }
}

// MARK: - FlowLayout (wrapping HStack for chips)
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, maxH: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width { x = 0; y += maxH + spacing; maxH = 0 }
            x += size.width + spacing
            maxH = max(maxH, size.height)
        }
        return CGSize(width: width, height: y + maxH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, maxH: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX { x = bounds.minX; y += maxH + spacing; maxH = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            maxH = max(maxH, size.height)
        }
    }
}
