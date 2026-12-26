import SwiftUI

/// The titles of a set, those owned and those missing, and what the rest cost.
struct SetView: View {
    let kind: CollectionSet.Kind
    let name: String

    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var factsVM: FactsViewModel

    private enum Target: Hashable { case wantAll, member(String), tryAgain }
    @FocusState private var focus: Target?
    @State private var set: CollectionSet? = nil
    @State private var hasFailed = false
    /// What the store has of the missing ones. Nil while it is being asked.
    @State private var inStore: [String: iTunesResult]? = nil
    @State private var openTitle: iTunesResult? = nil

    var body: some View {
        let progress = set.map { SetProgress($0, library: libraryVM.items, facts: factsVM.facts) }
        let cards = progress.map(cards) ?? []

        ArchivePage(title: set?.name.isEmpty == false ? set!.name : name, detail: detail(progress)) {
            if set == nil || (inStore == nil && !hasFailed) {
                ProgressView()
                    .tint(ArchiveTheme.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Something has to have focus, or Back leaves the app.
                    .focusable()
            } else if hasFailed {
                message("Couldn’t look this up", canTryAgain: true)
            } else if cards.isEmpty {
                message("Nothing to show here. The store has none of these.", canTryAgain: false)
            } else {
                offer(progress)
                    .focusSection()
                ScrollView {
                    LazyVGrid(columns: ArchiveGrid.columns, alignment: .leading, spacing: ArchiveGrid.rowSpacing) {
                        ForEach(cards) { card in
                            Button { openTitle = card.title } label: {
                                PosterCardView(result: card.title, item: card.item)
                                    // What is missing stands back a little.
                                    .opacity(card.item == nil && !isPerson ? 0.72 : 1)
                            }
                            .buttonStyle(ArchivePosterButtonStyle())
                            .focused($focus, equals: .member(card.id))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 24)
                }
                .focusSection()
                .defaultFocus($focus, cards.first.map { .member($0.id) }, priority: .userInitiated)
            }
        }
        .task { await load() }
        .fullScreenCover(item: $openTitle) { title in
            TitleView(title: title, origin: .search(listID: nil))
        }
    }

    private var isPerson: Bool { if case .person = kind { true } else { false } }

    private struct Card: Identifiable {
        let id: String
        let title: iTunesResult
        let item: LibraryItem?
    }

    /// The titles that can be shown: those in the library, and those that this
    /// country's store has.
    private func cards(_ progress: SetProgress) -> [Card] {
        progress.members.compactMap { member in
            let item = progress.items[member.id]
            guard var title = inStore?[member.id] ?? item.map(iTunesResult.init) else { return nil }
            if let item {
                // The library's own copy, whichever version the store lists.
                title = iTunesResult(item)
                title.price = factsVM[item]?.price ?? inStore?[member.id]?.price
                title.currency = factsVM[item]?.currency ?? inStore?[member.id]?.currency
            }
            return Card(id: member.id, title: title, item: item)
        }
    }

    private func detail(_ progress: SetProgress?) -> String {
        guard let progress, let inStore else { return " " }
        // What this country's store does not have cannot be missing.
        let total = progress.members.filter { !progress.isMissing($0) || inStore[$0.id] != nil }.count
        if isPerson { return "You own \(progress.owned) of \(total) in the store." }
        if progress.owned == total { return total == 1 ? "You own it." : "Complete. You own all \(total)." }
        return "You own \(progress.owned) of \(total)."
    }

    /// The missing titles that the store has and that are not wanted yet.
    private func unwanted(_ progress: SetProgress) -> [iTunesResult] {
        progress.missing.filter { progress.items[$0.id] == nil }.compactMap { inStore?[$0.id] }
    }

    @ViewBuilder
    private func offer(_ progress: SetProgress?) -> some View {
        if let progress, !isPerson {
            let missing = progress.missing.compactMap { inStore?[$0.id] }
            let unwanted = unwanted(progress)
            HStack(spacing: 40) {
                if !unwanted.isEmpty, unwanted.count <= 40 {
                    Button { for title in unwanted { libraryVM.add(title, isWanted: true) } } label: {
                        ArchiveButtonLabel(title: unwanted.count == 1 ? "Want the Missing One" : "Want the \(unwanted.count) Missing",
                                           systemImage: "bookmark", isFilled: true)
                    }
                    .buttonStyle(.archiveLabel(isFilled: true))
                    .focused($focus, equals: .wantAll)
                }
                if let quote = CollectionSet.quote(for: missing) {
                    Text(words(quote, currency: missing.first { $0.currency != nil }?.currency))
                        .font(ArchiveTheme.calloutFont())
                        .foregroundColor(ArchiveTheme.textPrimary)
                        .lineLimit(2)
                }
            }
            .padding(.leading, 6)
        }
    }

    private func words(_ quote: CollectionSet.Quote, currency: String?) -> String {
        let facts = TitleFacts(currency: currency)
        var text = quote.count == 1 ? "The missing one costs \(facts.money(quote.singly))."
            : "The \(quote.count) missing cost \(facts.money(quote.singly)) one by one."
        if let bundle = quote.bundle, let price = bundle.price {
            text += " “\(bundle.name)” has several of them for \(facts.money(price)), \(facts.money(quote.saving)) less."
        }
        return text
    }

    private func message(_ text: String, canTryAgain: Bool) -> some View {
        VStack(spacing: 24) {
            Text(text)
                .font(ArchiveTheme.calloutFont())
                .foregroundColor(ArchiveTheme.textMuted)
            if canTryAgain {
                Button { Task { await load() } } label: {
                    ArchiveButtonLabel(title: "Try Again", systemImage: "arrow.clockwise", isFilled: true)
                }
                .buttonStyle(.archiveLabel(isFilled: true))
                .focused($focus, equals: .tryAgain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusable(!canTryAgain)
    }

    private func load() async {
        guard inStore == nil else { return }
        hasFailed = false
        guard let found = await factsVM.set(kind, name: name) else {
            hasFailed = true
            return
        }
        set = found
        let progress = SetProgress(found, library: libraryVM.items, facts: factsVM.facts)
        let answer = await factsVM.inStore(progress.missing)
        guard !Task.isCancelled else { return }
        inStore = answer
        // The controls exist a turn later.
        let first = cards(progress).first?.id
        DispatchQueue.main.async { focus = first.map { .member($0) } }
    }
}
