import SwiftUI

/// What there is to do with a collection: something to watch tonight, prices
/// worth buying at, films that gained 4K, and sets to complete.
///
/// Every shelf comes out of the library, but for the last one, which is the
/// store's. A shelf with nothing on it is left out.
struct DiscoverView: View {
    let openSearch: () -> Void

    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var factsVM: FactsViewModel

    private enum Target: Hashable {
        case open, another, stats, wall, phone, search
        case card(shelf: String, id: String)
    }
    @FocusState private var focus: Target?

    private enum Cover: Identifiable, Hashable {
        /// From the library, or from the store.
        case title(iTunesResult, isInLibrary: Bool)
        case set(CollectionSet.Kind, name: String)
        case stats, wall, phone

        var id: Self { self }
    }
    @State private var cover: Cover? = nil

    /// Tonight's suggestion. It stays until another is asked for.
    @State private var pickID: String? = nil
    @State private var genre: String? = nil
    @State private var length: LibraryFilter.Length? = nil

    var body: some View {
        let items = libraryVM.items
        let shelves = factsVM.shelves(for: items)

        ZStack {
            ArchiveTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 44) {
                    top(items)
                        .focusSection()
                        .defaultFocus($focus, items.isEmpty ? .search : pick(items) == nil ? .stats : .open, priority: .userInitiated)

                    titles("Worth Buying Now", "Wanted titles at your price, or at their lowest",
                           shelves.worthBuying)
                    titles("Now in 4K", "Titles you own that Apple has upgraded since you added them",
                           shelves.gained4K)
                    sets(shelves.sets)
                    people(shelves.people)
                    titles("Gone From the Store", "Titles you own that Apple no longer sells here", shelves.gone)
                    lows

                    if factsVM.isRefreshing {
                        Text("Still looking up your titles. More appears here as it goes.")
                            .font(ArchiveTheme.calloutFont())
                            .foregroundColor(ArchiveTheme.textMuted)
                    }
                }
                .padding(.top, 20)
                .padding(.bottom, 80)
            }
            .scrollClipDisabled()
        }
        .task { await factsVM.loadLows() }
        .onAppear { if pick(items) == nil { chooseAnother() } }
        .onChange(of: genre) { _, _ in chooseAnother() }
        .onChange(of: length) { _, _ in chooseAnother() }
        .fullScreenCover(item: $cover) { cover in
            switch cover {
            case .title(let title, let isInLibrary):
                TitleView(title: title, origin: isInLibrary ? .library : .search(listID: nil))
            case .set(let kind, let name): SetView(kind: kind, name: name)
            case .stats: StatsView(stats: CollectionStats(libraryVM.items, facts: factsVM.facts))
            case .wall: PosterWallView(titles: libraryVM.items.filter { !$0.holding.isWanted })
            case .phone: PhoneView()
            }
        }
    }

    // MARK: - Tonight

    /// The suggestion, while it is still one: owned and not watched.
    private func pick(_ items: [LibraryItem]) -> LibraryItem? {
        items.first { $0.id == pickID && !$0.watched && !$0.holding.isWanted }
    }

    private func chooseAnother() {
        pickID = Discovery.tonight(libraryVM.items, facts: factsVM.facts, genre: genre, length: length, except: pickID)?.id
    }

    private func top(_ items: [LibraryItem]) -> some View {
        HStack(alignment: .top, spacing: 48) {
            if let item = pick(items) {
                PosterImage(artworkURL: item.artworkURL, title: item.title, size: CGSize(width: 260, height: 390))
                    .overlay(Rectangle().stroke(ArchiveTheme.border, lineWidth: 1))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 14) {
                ArchiveSectionLabel("Tonight")
                if let item = pick(items) {
                    Text(item.name)
                        .font(ArchiveTheme.titleFont(size: 60))
                        .foregroundColor(ArchiveTheme.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    Text(line(for: item))
                        .font(ArchiveTheme.calloutFont())
                        .foregroundColor(ArchiveTheme.textMuted)
                        .lineLimit(2)
                } else {
                    Text(nothingToPick(items))
                        .font(ArchiveTheme.titleFont(size: 40))
                        .foregroundColor(ArchiveTheme.textPrimary)
                        .lineLimit(3)
                }
                Spacer(minLength: 0)
                buttons(items)
            }
            .frame(maxWidth: .infinity, minHeight: 390, alignment: .leading)
            .focusSection()
            collection(items)
                // As tall as the poster, or right from the row of buttons at the
                // bottom leads nowhere.
                .frame(width: 300, height: 390, alignment: .top)
                .focusSection()
        }
    }

    private func nothingToPick(_ items: [LibraryItem]) -> String {
        if items.isEmpty { return "Your library is empty. Add titles from Search, or a whole list from your phone." }
        if genre != nil || length != nil { return "Nothing you haven’t watched fits that." }
        return "You’ve watched everything you own."
    }

    private func line(for item: LibraryItem) -> String {
        let facts = factsVM[item]
        var parts = [item.season, item.year > 0 ? item.yearText : nil, item.genres.prefix(2).joined(separator: ", ")]
        parts.append(facts?.minutes.flatMap { minutes in
            var title = iTunesResult(item)
            title.minutes = minutes
            return title.length
        })
        if item.type == .film { parts.append(facts?.maker.map { "directed by \($0)" }) }
        parts.append(facts?.imdbRating.map { "IMDb " + $0.formatted(.number.precision(.fractionLength(1))) })
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func buttons(_ items: [LibraryItem]) -> some View {
        HStack(spacing: 22) {
            if let item = pick(items) {
                Button { cover = .title(iTunesResult(item), isInLibrary: true) } label: {
                    ArchiveButtonLabel(title: "Open", isFilled: true)
                }
                .buttonStyle(.archiveLabel(isFilled: true))
                .focused($focus, equals: .open)
                Button(action: chooseAnother) {
                    ArchiveButtonLabel(title: "Another", systemImage: "shuffle")
                }
                .buttonStyle(.archiveLabel())
                .focused($focus, equals: .another)
            }
            if items.isEmpty {
                Button(action: openSearch) {
                    ArchiveButtonLabel(title: "Search Apple TV", systemImage: "magnifyingglass", isFilled: true)
                }
                .buttonStyle(.archiveLabel(isFilled: true))
                .focused($focus, equals: .search)
            } else {
                menu(genre ?? "Any Genre", icon: "theatermasks", $genre,
                     LibraryViewModel.genrePills(from: items.filter { !$0.holding.isWanted }), any: "Any Genre") { $0 }
                menu(length?.title ?? "Any Length", icon: "clock", $length, LibraryFilter.Length.allCases,
                     any: "Any Length", \.title)
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// What there is to do with the collection as a whole.
    private func collection(_ items: [LibraryItem]) -> some View {
        VStack(spacing: 22) {
            if !items.isEmpty {
                Button { cover = .stats } label: {
                    ArchiveButtonLabel(title: "In Numbers", systemImage: "chart.bar", expands: true)
                }
                .buttonStyle(.archiveLabel())
                .focused($focus, equals: .stats)
            }
            if items.contains(where: { !$0.holding.isWanted }) {
                Button { cover = .wall } label: {
                    ArchiveButtonLabel(title: "Poster Wall", systemImage: "square.grid.3x3", expands: true)
                }
                .buttonStyle(.archiveLabel())
                .focused($focus, equals: .wall)
            }
            Button { cover = .phone } label: {
                ArchiveButtonLabel(title: "Import", systemImage: "iphone", expands: true)
            }
            .buttonStyle(.archiveLabel())
            .focused($focus, equals: .phone)
            .accessibilityLabel("Import and export")
        }
    }

    private func menu<Value: Hashable>(_ title: String, icon: String, _ selection: Binding<Value?>, _ values: [Value],
                                       any: String, _ name: @escaping (Value) -> String) -> some View {
        Menu {
            Picker(any, selection: selection) {
                Text(any).tag(Value?.none)
                ForEach(values, id: \.self) { Text(name($0)).tag(Value?.some($0)) }
            }
        } label: {
            ArchiveButtonLabel(title: title, systemImage: icon)
        }
        .buttonStyle(.archiveLabel())
    }

    // MARK: - Shelves

    private func shelf(_ name: String, _ detail: String, @ViewBuilder _ cards: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name)
                .font(ArchiveTheme.titleFont(size: 36))
                .foregroundColor(ArchiveTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .padding(.top, 2)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: ArchiveGrid.spacing) { cards() }
                    .padding(.vertical, 24)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .focusSection()
    }

    @ViewBuilder
    private func titles(_ name: String, _ detail: String, _ items: [LibraryItem]) -> some View {
        if !items.isEmpty {
            shelf(name, detail) {
                ForEach(items) { item in
                    Button { cover = .title(iTunesResult(item), isInLibrary: true) } label: {
                        PosterCardView(item: item, facts: factsVM[item])
                    }
                    .buttonStyle(ArchivePosterButtonStyle())
                    .focused($focus, equals: .card(shelf: name, id: item.id))
                }
            }
        }
    }

    @ViewBuilder
    private func sets(_ sets: [SetProgress]) -> some View {
        if !sets.isEmpty {
            shelf("Complete the Set", "Series and shows you have started") {
                ForEach(sets.prefix(30)) { progress in
                    Button { cover = .set(progress.set.kind, name: progress.set.name) } label: { SetCard(progress: progress) }
                        .buttonStyle(ArchivePosterButtonStyle())
                        .focused($focus, equals: .card(shelf: "sets", id: progress.id))
                }
            }
        }
    }

    @ViewBuilder
    private func people(_ people: [Discovery.Person]) -> some View {
        if !people.isEmpty {
            shelf("The People on Your Shelves", "Directors and actors you own several films of") {
                ForEach(people) { person in
                    Button { cover = .set(.person(person.link.id), name: person.link.name) } label: {
                        textCard(person.link.name, "\(person.films) films", person.isDirector ? "DIRECTOR" : "ACTOR")
                    }
                    .buttonStyle(ArchivePosterButtonStyle())
                    .focused($focus, equals: .card(shelf: "people", id: person.id))
                }
            }
        }
    }

    @ViewBuilder
    private var lows: some View {
        // What is owned already is no bargain.
        let titles = factsVM.lows.filter { libraryVM.item(iTunesID: $0.id)?.holding.isWanted != false }
        if !titles.isEmpty {
            shelf("At Their Lowest in the Store", "Films that have never been cheaper. From CheapCharts") {
                ForEach(titles) { title in
                    Button { cover = .title(title, isInLibrary: false) } label: {
                        PosterCardView(result: title, item: libraryVM.item(iTunesID: title.id))
                    }
                    .buttonStyle(ArchivePosterButtonStyle())
                    .focused($focus, equals: .card(shelf: "lows", id: title.id))
                }
            }
        }
    }

    private func textCard(_ name: String, _ detail: String, _ kind: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kind)
                .font(ArchiveTheme.monoFont(size: 18))
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(2)
            Text(name)
                .font(ArchiveTheme.titleFont(size: 30))
                .foregroundColor(ArchiveTheme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Text(detail)
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.accent)
        }
        .padding(18)
        .frame(width: 280, height: 190, alignment: .topLeading)
        .background(ArchiveTheme.cardBg)
        .overlay(Rectangle().stroke(ArchiveTheme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// A set someone has started: the posters they have, and how many are missing.
private struct SetCard: View {
    let progress: SetProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(posters.enumerated()), id: \.offset) { _, item in
                    PosterImage(artworkURL: item?.artworkURL ?? "", title: item?.title ?? progress.set.name,
                                size: CGSize(width: 110, height: 165))
                        .opacity(item == nil ? 0.35 : 1)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(progress.set.name)
                    .font(ArchiveTheme.titleFont(size: 26))
                    .foregroundColor(ArchiveTheme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 14) {
                    GeometryReader { space in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(ArchiveTheme.border)
                            Rectangle().fill(ArchiveTheme.accent)
                                .frame(width: space.size.width * CGFloat(progress.owned) / CGFloat(max(progress.total, 1)))
                        }
                    }
                    .frame(height: 8)
                    Text("\(progress.owned) of \(progress.total)")
                        .font(ArchiveTheme.monoFont(size: 20))
                        .foregroundColor(ArchiveTheme.accent)
                        .fixedSize()
                }
            }
            .padding(14)
        }
        .frame(width: 330)
        .background(ArchiveTheme.cardBg)
        .overlay(Rectangle().stroke(ArchiveTheme.border, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(progress.set.name), you own \(progress.owned) of \(progress.total)")
    }

    /// Three places: what is owned first, then gaps.
    private var posters: [LibraryItem?] {
        let owned = progress.members.filter { !progress.isMissing($0) }.compactMap { progress.items[$0.id] }
        return (0..<3).map { $0 < owned.count ? owned[$0] : nil }
    }
}
