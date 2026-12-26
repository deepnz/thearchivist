import SwiftUI
import UIKit

/// Search, on the system's own search screen: the keyboard along the top, and
/// what it finds underneath, refreshed as you type.
///
/// Results come in two rows, films and TV shows, each going on to the right for
/// as long as there is more. One grid of both put thirteen seasons ahead of the
/// film for "star wars".
struct SearchView: View {
    /// Goes back to the watchlist that someone came from to find a title.
    let returnToList: () -> Void

    @EnvironmentObject var searchVM: SearchViewModel
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var factsVM: FactsViewModel

    private enum Target: Hashable {
        case card(String)
        /// A title in the library, found by its name or by who is in it.
        case owned(String)
        case more(MediaType)
        case tryAgain
    }

    @FocusState private var focus: Target?

    /// The card focus last left, so coming back from the keyboard, or from the
    /// title's page, picks up there.
    @State private var lastCard: String? = nil
    @State private var openTitle: iTunesResult? = nil
    @State private var field = FieldText()

    /// What the system's field last said it holds.
    ///
    /// Not observed, so a letter does not redraw the field with its own text.
    /// Doing that on tvOS drops letters typed on an iPhone's remote: the field
    /// is handed back a text that is already one letter old.
    private final class FieldText {
        var value = ""
    }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ArchiveTheme.background.ignoresSafeArea())
                .searchable(text: Binding(get: { field.value }, set: textChanged),
                            prompt: "Films and TV shows")
                .onSubmit(of: .search) { searchVM.searchNow() }
        }
        // Back leads to where someone came from. Otherwise it goes to the tab
        // bar, as on every other page.
        .onExitCommand(perform: targetList == nil ? nil : returnToList)
        .fullScreenCover(item: $openTitle, onDismiss: SearchKeyboard.show) { title in
            TitleView(title: title, origin: .search(listID: searchVM.targetListID))
        }
    }

    private var targetList: Watchlist? {
        watchlistVM.watchlists.first { $0.id == searchVM.targetListID }
    }

    private func textChanged(_ text: String) {
        // Moving down from the letters reports the text again, unchanged. After
        // a failed search that started a new one, which took Try Again away
        // just as focus was going to it.
        guard text != field.value else { return }
        field.value = text
        searchVM.textChanged(to: text)
    }

    @ViewBuilder
    private var content: some View {
        switch searchVM.phase {
        case .idle:
            start
        case .searching:
            ProgressView()
                .tint(ArchiveTheme.accent)
                .accessibilityLabel("Searching")
        case .results(let results):
            rows(results)
        case .noMatches(let query) where !matches(query).isEmpty:
            ScrollView { libraryRow(query).padding(.top, 10) }
                .scrollClipDisabled()
        case .noMatches(let query):
            message("Nothing found for “\(query)”",
                    "Check the spelling, or try just the first word.")
        case .failed(.offline, _):
            message("You’re offline",
                    "Search needs the internet. It carries on when you’re connected again.", canTryAgain: true)
        case .failed(.busy, _):
            message("Too many searches at once",
                    "The search service needs a short break. Try again in a minute.", canTryAgain: true)
        case .failed(.unavailable, let query):
            message("Couldn’t search for “\(query)”",
                    "The search service didn’t answer.", canTryAgain: true)
        }
    }

    // MARK: - Messages

    private var start: some View {
        VStack(spacing: 40) {
            ArchiveWordmark(titleSize: 92, taglineSize: 24, alignment: .center)
                .opacity(0.3)
            VStack(spacing: 12) {
                Text(targetList.map { "Find a title to add to “\($0.name)”." }
                     ?? "Films and TV shows appear as you type.")
                // Typing is the slow part of a search on a TV, and nothing else
                // on the screen says that it can be skipped.
                Text("To say a title instead of typing it, hold the microphone button on the remote.")
            }
            .font(ArchiveTheme.calloutFont())
            .foregroundColor(ArchiveTheme.textMuted)
        }
    }

    private func message(_ title: String, _ detail: String, canTryAgain: Bool = false) -> some View {
        VStack(spacing: 16) {
            Text(title)
                .font(ArchiveTheme.titleFont(size: 40))
                .foregroundColor(ArchiveTheme.textPrimary)
                .lineLimit(2)
            Text(detail)
                .font(ArchiveTheme.calloutFont())
                .foregroundColor(ArchiveTheme.textMuted)
            if canTryAgain {
                Button { searchVM.searchNow() } label: {
                    ArchiveButtonLabel(title: "Try Again", systemImage: "arrow.clockwise", isFilled: true)
                }
                .buttonStyle(.archiveLabel(isFilled: true))
                .focused($focus, equals: .tryAgain)
                .padding(.top, 12)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 1100)
    }

    // MARK: - Results

    private func rows(_ results: SearchResults) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ForEach(results.rows) { row in
                    resultRow(row, isFirst: row.id == results.rows.first?.id, query: results.query)
                }
                // Last, as someone here is mostly after what they do not have.
                libraryRow(results.query)
            }
            .padding(.top, 10)
            .padding(.bottom, 60)
            // Down from the keyboard lands on the best match, or on the card
            // left last. Left to geometry, it landed on whichever card sat under
            // the last key.
            .focusSection()
            .defaultFocus($focus, entryPoint(results), priority: .userInitiated)
        }
        .scrollClipDisabled()
        .onChange(of: focus) { _, target in
            if case .card(let id) = target { lastCard = id }
        }
        .onChange(of: results) { old, new in
            guard old.query != new.query else { return }
            // Someone already among the results keeps their place if the title
            // is still there. If it is not, focus would have nowhere to be.
            guard case .card(let id) = focus, !new.contains(id) else {
                if focus == nil { lastCard = nil }
                return
            }
            lastCard = nil
            focus = entryPoint(new)
        }
    }

    private func entryPoint(_ results: SearchResults) -> Target? {
        if let lastCard, results.contains(lastCard) { return .card(lastCard) }
        return results.rows.first?.titles.first.map { .card($0.id) }
    }

    private func matches(_ query: String) -> [LibraryItem] {
        Discovery.matches(query, in: libraryVM.items, facts: factsVM.facts)
    }

    /// The library's own titles that fit, which a search by an actor or a
    /// director finds too.
    @ViewBuilder
    private func libraryRow(_ query: String) -> some View {
        let items = matches(query)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ArchiveSectionLabel("In your library")
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: ArchiveGrid.spacing) {
                        ForEach(items) { item in
                            Button { openTitle = iTunesResult(item) } label: {
                                PosterCardView(item: item, facts: factsVM[item])
                            }
                            .buttonStyle(ArchivePosterButtonStyle())
                            .focused($focus, equals: .owned(item.id))
                        }
                    }
                    .padding(.vertical, 22)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            .focusSection()
        }
    }

    private func resultRow(_ row: SearchRow, isFirst: Bool, query: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 20) {
                Text(row.type == .film ? "FILMS" : "TV SHOWS")
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(3)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                // The results stay while the next search runs, so the page says
                // which text they are for, and which list if they are for one.
                if isFirst {
                    if searchVM.isSearching {
                        ProgressView()
                            .tint(ArchiveTheme.accent)
                            .scaleEffect(0.6)
                            .frame(height: 20)
                    }
                    Text("“\(query)”" + (targetList.map { ", for “\($0.name)”" } ?? ""))
                        .foregroundColor(ArchiveTheme.textMuted)
                        .lineLimit(1)
                }
            }
            .font(ArchiveTheme.captionFont())

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: ArchiveGrid.spacing) {
                    ForEach(row.titles) { title in
                        Button { openTitle = title } label: {
                            PosterCardView(result: title, item: libraryVM.item(iTunesID: title.id))
                        }
                        .buttonStyle(ArchivePosterButtonStyle())
                        .focused($focus, equals: .card(title.id))
                        .onAppear {
                            // Asked for while the last cards come into view, so
                            // the next ones are there before focus is.
                            if row.titles.suffix(6).contains(title) { searchVM.loadMore(row.type) }
                        }
                    }
                    rowEnd(row)
                }
                .padding(.vertical, 22)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .focusSection()
    }

    /// After the last card: a spinner while more are on their way, or a way to
    /// ask again.
    @ViewBuilder
    private func rowEnd(_ row: SearchRow) -> some View {
        switch row.paging {
        case .loading:
            ProgressView()
                .tint(ArchiveTheme.accent)
                .frame(width: 220, height: 330)
        case .failed:
            Button { searchVM.loadMore(row.type) } label: {
                VStack(spacing: 18) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 40))
                        .foregroundColor(ArchiveTheme.accent)
                    Text("Couldn’t load more.\nTry Again")
                        .font(ArchiveTheme.captionFont())
                        .foregroundColor(ArchiveTheme.textPrimary)
                        .multilineTextAlignment(.center)
                }
                .padding(12)
                .frame(width: 220, height: 330)
                .background(ArchiveTheme.surface)
                .overlay(Rectangle().stroke(ArchiveTheme.border, lineWidth: 1))
            }
            .buttonStyle(ArchivePosterButtonStyle())
            .focused($focus, equals: .more(row.type))
        case .idle:
            EmptyView()
        }
    }
}

/// The letters above the results.
///
/// Naming a new list on a title's page takes the keyboard away from the search
/// page, which only puts its letters back when it appears. A cover closing does
/// not count as that, and giving the search field the keyboard again brings no
/// letters either, so this tells the page that it has appeared. Focus and
/// scroll position stay as they are.
@MainActor
private enum SearchKeyboard {
    static func show() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let page = scenes.lazy.compactMap({ $0.keyWindow?.rootViewController?.searchPage }).first
        else { return }
        for isAppearing in [false, true] {
            page.beginAppearanceTransition(isAppearing, animated: false)
            page.endAppearanceTransition()
        }
    }
}

private extension UIViewController {
    /// The system's search page in this controller, or in one inside it.
    var searchPage: UISearchContainerViewController? {
        (self as? UISearchContainerViewController) ?? children.lazy.compactMap(\.searchPage).first
    }
}

extension SearchResults {
    func contains(_ id: String) -> Bool {
        rows.contains { $0.titles.contains { $0.id == id } }
    }
}
