import Foundation

/// What can be done with a title on its page, wherever the page was opened
/// from, and the words that go with it.
///
/// One rule covers all of it: only titles in the library can be on a watchlist
/// or be marked watched, so doing either to a search result adds it to the
/// library as well. Every action returns a sentence saying what it did.
@MainActor
struct TitleActions {
    let title: iTunesResult
    let library: LibraryViewModel
    let watchlists: WatchlistViewModel

    /// The library's copy, or nil while the title is only a search result.
    var item: LibraryItem? { library.item(iTunesID: title.id) }

    /// Whether it is wanted rather than owned.
    var isWanted: Bool { item?.holding.isWanted == true }

    func isOn(_ list: Watchlist) -> Bool { list.contains(iTunesID: title.id) }

    // MARK: - Actions

    /// Puts the title in the library as one that is owned.
    func addToLibrary() -> String {
        guard isWanted else {
            library.add(title)
            return "Added to your library."
        }
        update { holding in
            holding.isWanted = false
            holding.targetPrice = nil
        }
        return "It’s yours. Moved from Wanted to your library."
    }

    /// Puts the title on the Wanted shelf, or takes it off again.
    func toggleWanted() -> String {
        if isWanted { return removeFromLibrary() }
        library.add(title, isWanted: true)
        update { $0.isWanted = true }
        return "Wanted. Its price is on your Wanted shelf."
    }

    /// Changes what its owner keeps about it.
    func update(_ change: (inout Holding) -> Void) {
        guard let item else { return }
        library.update(item.id) { change(&$0.holding) }
    }

    /// Gives it one to five stars. The number it has already takes them off.
    func rate(_ stars: Int) {
        update { $0.stars = $0.stars == stars ? nil : stars }
    }

    func toggle(_ disc: Disc) {
        update { holding in
            if holding.discs.contains(disc) {
                holding.discs.removeAll { $0 == disc }
            } else {
                holding.discs = Disc.allCases.filter { holding.discs.contains($0) || $0 == disc }
            }
        }
    }

    /// Puts the title on a list, or takes it off.
    func toggle(_ list: Watchlist) -> String {
        if isOn(list) {
            watchlists.take(title.id, off: list.id)
            return "Taken off “\(list.name)”. It is still in your library."
        }
        let isNew = item == nil
        library.add(title)
        watchlists.add(title.id, to: list.id)
        return isNew ? "Added to your library and to “\(list.name)”." : "Added to “\(list.name)”."
    }

    /// Makes a list with the title on it. Returns nil for a blank name.
    func createList(named name: String) -> String? {
        guard let list = watchlists.createList(named: name, holding: [title.id]) else { return nil }
        let isNew = item == nil
        library.add(title)
        return isNew ? "Added to your library and to “\(list.name)”." : "Added to “\(list.name)”."
    }

    func toggleWatched() -> String {
        let isNew = item == nil
        let id = library.add(title).id
        library.update(id) { item in
            item.watched.toggle()
            item.holding.lastWatched = item.watched ? Date() : nil
        }
        if isNew { return "Added to your library, marked watched." }
        return item?.watched == true ? "Marked watched." : "Marked unwatched."
    }

    func toggle(genre: String) {
        guard let item else { return }
        library.update(item.id) { item in
            if item.genres.contains(genre) {
                item.genres.removeAll { $0 == genre }
            } else {
                item.genres.append(genre)
            }
        }
    }

    /// Adds a genre typed by hand. One that differs from an existing genre only
    /// in case selects that genre, so "drama" does not become a second Drama.
    func add(genre: String, known: [String]) {
        let genre = genre.trimmingCharacters(in: .whitespaces)
        guard let item, !genre.isEmpty else { return }
        let match = (item.genres + known).first { $0.caseInsensitiveCompare(genre) == .orderedSame } ?? genre
        guard !item.genres.contains(match) else { return }
        library.update(item.id) { $0.genres.append(match) }
    }

    /// Takes the title out of the library and off every list. If it cannot be
    /// deleted, it returns to all of them.
    func removeFromLibrary() -> String {
        guard let item else { return "" }
        let wasWanted = item.holding.isWanted
        let lists = watchlists.lists(containing: title.id)
        for list in lists { watchlists.take(title.id, off: list.id) }
        let (id, watchlists) = (title.id, watchlists)
        library.remove(item) {
            for list in lists { watchlists.add(id, to: list.id) }
        }
        return wasWanted ? "Taken off Wanted." : "Removed from your library."
    }

    // MARK: - Wording

    /// What the library button does.
    var libraryHint: String {
        if isWanted { return "Moves it from Wanted to the titles you own." }
        return item == nil ? "You own it: gives it a catalogue number and a place in your library."
                           : "Removes it from your library."
    }

    var wantedHint: String {
        isWanted ? "Takes it off your Wanted shelf." : "Puts it on your Wanted shelf, and watches its price."
    }

    /// What the watched button does besides what its name says.
    var watchedHint: String {
        item == nil ? "Marks it watched, and adds it to your library." : ""
    }

    /// What choosing a list does.
    func hint(for list: Watchlist) -> String {
        if isOn(list) { return "Takes it off “\(list.name)”." }
        return item == nil ? "Adds it to “\(list.name)” and to your library." : "Adds it to “\(list.name)”."
    }

    var newListHint: String {
        item == nil ? "Starts a list with this title, and adds it to your library."
                    : "Starts a list with this title on it."
    }

    /// Asks before removing, naming the lists the title would leave.
    var removalQuestion: String {
        let places = [isWanted ? "your Wanted shelf" : "your library"] + watchlists.lists(containing: title.id).map { "“\($0.name)”" }
        return "“\(title.title)” will leave \(places.formatted(.list(type: .and)))."
    }
}

extension iTunesResult {
    /// A title already in the library, for opening its page.
    nonisolated init(_ item: LibraryItem) {
        self.init(id: item.iTunesID, title: item.title, year: item.year, type: item.type,
                  artworkURL: item.artworkURL, genre: item.genres.first)
    }
}
