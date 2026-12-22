import Foundation

/// The tags that titles are filed under.
nonisolated enum Genre {

    /// The ones that every title's page offers.
    static let common = [
        "Action", "Adventure", "Animation", "Biography", "Comedy", "Crime",
        "Documentary", "Drama", "Fantasy", "Horror", "Mystery", "Romance",
        "Sci-Fi", "Thriller", "War", "Western",
    ]

    /// Store genres that the tags above cover, or that say more than a tag
    /// needs to. Taken as they came, "Action & Adventure" sat between Action
    /// and Adventure in the genre row, and held titles that neither of them did.
    private static let storeGenres = [
        "Action & Adventure": ["Action", "Adventure"],
        "Sci-Fi & Fantasy": ["Sci-Fi", "Fantasy"],
        "Kids": ["Family"],
        "Kids & Family": ["Family"],
        "Nonfiction": ["Documentary"],
        "Music Documentaries": ["Documentary", "Music"],
        "Music Feature Films": ["Music"],
    ]

    /// Genres as tags: those of the store in the app's own words, each once, and
    /// any others as they are.
    static func tags(from genres: [String]) -> [String] {
        var seen = Set<String>()
        return genres.flatMap { storeGenres[$0] ?? [$0] }.filter { seen.insert($0).inserted }
    }
}
