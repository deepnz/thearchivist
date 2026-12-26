import SwiftUI

/// A title's card: its poster, with what it is and when it came out beneath.
///
/// Every page draws titles with this one, so a film looks the same as a search
/// result and in the library, but for the marks the page adds.
struct PosterCardView: View {
    let title: any CatalogueTitle
    /// The library's copy. Nil for a search result that is not in it.
    let item: LibraryItem?

    /// Whether the title is picked, where cards are picked rather than opened.
    var isPicked: Bool? = nil

    /// What is known about it, for the price and for 4K.
    var facts: TitleFacts? = nil

    private var marksLibrary = false

    /// Behind anything in a corner. Some posters are nearly white there.
    private static let backing = Color.black.opacity(0.82)

    /// A title in the library.
    init(item: LibraryItem, isPicked: Bool? = nil, facts: TitleFacts? = nil) {
        title = item
        self.facts = facts
        self.item = item
        self.isPicked = isPicked
    }

    /// A search result, marked when it is already in the library.
    init(result: iTunesResult, item: LibraryItem?) {
        title = result
        self.item = item
        marksLibrary = true
        facts = TitleFacts(price: result.price, currency: result.currency)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                PosterImage(artworkURL: title.artworkURL, title: title.title,
                            size: CGSize(width: 220, height: 330))

                // Keeps the title readable over the artwork.
                LinearGradient(
                    colors: [Color.black.opacity(0.9), Color.black.opacity(0.25), Color.clear],
                    startPoint: .bottom,
                    endPoint: .top
                )

                VStack(spacing: 0) {
                    HStack(alignment: .top) {
                        catalogBadge
                        Spacer(minLength: 6)
                        cornerMark
                    }
                    Spacer()
                    HStack(alignment: .bottom) {
                        // A season's number goes in the line below, where a
                        // long show name cannot push it out.
                        Text(title.name)
                            .font(ArchiveTheme.titleFont(size: 24))
                            .foregroundColor(ArchiveTheme.textPrimary)
                            .lineLimit(3)
                            .shadow(color: .black.opacity(0.8), radius: 4, y: 1)
                        Spacer(minLength: 8)
                        // Opposite the title rather than top right, where the
                        // genre is. An eye, since a check says that a title is
                        // picked, or in the library.
                        VStack(alignment: .trailing, spacing: 6) {
                            if facts?.has4K == true {
                                Text("4K")
                                    .font(ArchiveTheme.monoFont(size: 18).weight(.bold))
                                    .foregroundColor(ArchiveTheme.textPrimary)
                                    .shadow(color: .black.opacity(0.9), radius: 3)
                            }
                            if item?.watched == true {
                                Image(systemName: "eye.fill")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(ArchiveTheme.accent)
                                    .shadow(color: .black.opacity(0.9), radius: 3)
                            }
                        }
                    }
                }
                .padding(8)
            }
            .frame(width: 220, height: 330)
            // Clip the ZStack itself. The gradient and badge backgrounds have no
            // frame of their own, so without this they size to the proposal and
            // paint outside the poster box in a wider adaptive grid cell.
            .clipped()

            HStack(spacing: 8) {
                Circle()
                    .fill(title.type == .film ? ArchiveTheme.accent : ArchiveTheme.accent2)
                    .frame(width: 7, height: 7)
                Text(title.metadata)
                    .font(ArchiveTheme.monoFont(size: 20))
                    .foregroundColor(ArchiveTheme.textPrimary.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .frame(width: 220, alignment: .leading)
            .background(ArchiveTheme.cardBg)
        }
        .overlay(Rectangle().stroke(ArchiveTheme.border, lineWidth: 1))
        // One announcement for the card. Without this VoiceOver reads the
        // catalogue ID, genre and title one after another.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityAddTraits(isPicked == true ? .isSelected : [])
    }

    /// The catalogue ID, top left. In search results it carries a check, and is
    /// how a title says that it is already in the library.
    @ViewBuilder
    private var catalogBadge: some View {
        if let item {
            HStack(spacing: 6) {
                if marksLibrary {
                    Image(systemName: isWanted ? "bookmark.fill" : "checkmark")
                        .font(.system(size: 14, weight: .heavy))
                }
                Text(isWanted ? "WANTED" : item.catalogLabel)
                    .font(ArchiveTheme.monoFont(size: marksLibrary ? 18 : ArchiveTheme.badgeSize)
                        .weight(marksLibrary ? .bold : .regular))
                    .kerning(1)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundColor(marksLibrary ? .black : ArchiveTheme.accent)
            .padding(.horizontal, 7)
            .frame(height: marksLibrary ? 28 : 25)
            .background(marksLibrary ? ArchiveTheme.accent : Self.backing)
        }
    }

    /// Top right: the first genre, or a check where titles are being picked.
    @ViewBuilder
    private var cornerMark: some View {
        if let isPicked {
            Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 34, weight: .bold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(isPicked ? Color.black : ArchiveTheme.textPrimary, ArchiveTheme.accent)
                // Inside the ring, which it must not show around.
                .background(Circle().fill(Self.backing).padding(3))
                .shadow(color: .black.opacity(0.9), radius: 4)
        } else if marksLibrary || isWanted {
            // What matters about a title someone does not own yet. Gold when it
            // is down to a price worth buying at.
            if item == nil || isWanted, let price = facts?.priceText {
                let isGood = item?.isWorthBuying(facts) == true
                Text(price)
                    .font(ArchiveTheme.monoFont(size: 19).weight(.bold))
                    .foregroundColor(isGood ? .black : ArchiveTheme.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .frame(height: 28)
                    .background(isGood ? ArchiveTheme.accent : Self.backing)
            }
        } else if let genre = item?.genres.first {
            // Truncates rather than colliding with the catalogue ID when a
            // custom genre runs long.
            Text(genre.uppercased())
                .font(ArchiveTheme.monoFont(size: ArchiveTheme.badgeSize - 1))
                .foregroundColor(ArchiveTheme.accent)
                .kerning(1)
                .lineLimit(1)
                .truncationMode(.tail)
                // No more, or "DOCUMENTARY" would not fit beside the ID.
                .padding(.horizontal, 5)
                .frame(height: 25)
                .background(Self.backing)
                .overlay(Rectangle().strokeBorder(ArchiveTheme.accent.opacity(0.35), lineWidth: 1))
        }
    }

    private var isWanted: Bool { item?.holding.isWanted == true }

    private var spokenLabel: String {
        var label = title.spokenDescription
        if isWanted {
            label += ", wanted"
        } else if marksLibrary, item != nil {
            label += ", in your library"
        }
        if item == nil || isWanted, let price = facts?.priceText { label += ", \(price)" }
        if item?.isWorthBuying(facts) == true { label += ", a good price" }
        if facts?.has4K == true { label += ", 4K" }
        if item?.watched == true { label += ", watched" }
        return label
    }
}
