import SwiftUI

enum ArchiveTheme {
    // MARK: - Colors
    static let background    = Color(hex: "#0a0806")
    static let surface       = Color(hex: "#110e0b")
    static let accent        = Color(hex: "#c8973a") // gold
    static let accent2       = Color(hex: "#8b2635") // crimson
    // Crimson for words. `accent2` is 2.3:1 against the background, fine for a
    // stripe and hard to read as "Delete". The same hue at 5.2:1.
    static let accent2Text   = Color(hex: "#cf5f6b")
    static let textPrimary   = Color(hex: "#e8dcc8")
    // Secondary text. Was #6b5d4a, which is 3.1:1 against the background:
    // under the 4.5:1 minimum for text, and unreadable at small sizes from a
    // sofa. This keeps the same warm hue at 4.8:1 (4.6:1 on `surface`).
    static let textMuted     = Color(hex: "#8a7a63")
    static let border        = Color(hex: "#2a2218")

    // MARK: - Typography
    // Uses available font variants: PlayfairDisplay-Regular, PlayfairDisplay-Italic
    // CourierPrime-Regular, CourierPrime-Bold, CourierPrime-Italic
    static func titleFont(size: CGFloat = 32) -> Font {
        .custom("PlayfairDisplay-Italic", size: size)
    }
    static func bodyFont(size: CGFloat = 18) -> Font {
        .custom("CourierPrime-Regular", size: size)
    }
    static func monoFont(size: CGFloat = 14) -> Font {
        .custom("CourierPrime-Regular", size: size)
    }

    // MARK: - Type scale
    // tvOS is read from across a room. Apple's smallest system text style on
    // tvOS (caption2) is 23pt; much of this app's secondary text was set at
    // 9-16pt, which is legible on a laptop and not from a sofa. These are the
    // floors to use instead of ad hoc sizes.

    /// Letterspaced uppercase labels and metadata lines: section labels,
    /// counts, card meta, footers. The smallest size for text people read.
    static let captionSize: CGFloat = 22
    /// Supporting sentences: empty states, errors, banners.
    static let calloutSize: CGFloat = 24
    /// Badges overlaid on a 220pt poster, where width is the constraint.
    /// Decorative chrome only; anything people need to read goes elsewhere.
    static let badgeSize: CGFloat = 15

    static func captionFont() -> Font { monoFont(size: captionSize) }
    static func calloutFont() -> Font { monoFont(size: calloutSize) }
    // MARK: - Card background (from archive.html --card-bg)
    static let cardBg = Color(hex: "#1a1510")

    // MARK: - Poster gradient fallback

    /// Fallback gradients for posters without artwork, from archive.html.
    /// Parsed once rather than on every call: the grid asks for one per card.
    private static let posterGradients: [LinearGradient] = {
        let stops: [(top: String, bottom: String)] = [
            ("#1a2a3a", "#0d1a2a"),
            ("#2a1a1a", "#1a0d0d"),
            ("#1a2a1a", "#0d1a0d"),
            ("#2a1a2a", "#1a0d1a"),
            ("#2a2a1a", "#1a1a0d"),
            ("#1a2a2a", "#0d1a1a"),
            ("#231a2a", "#130d1a"),
            ("#2a221a", "#1a150d"),
        ]
        return stops.map {
            LinearGradient(colors: [Color(hex: $0.top), Color(hex: $0.bottom)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }()

    /// The gradient for a title, the same one on every launch.
    static func posterGradient(for title: String) -> LinearGradient {
        posterGradients[posterGradientIndex(for: title, count: posterGradients.count)]
    }

    /// Which gradient a title gets.
    ///
    /// This used `title.hashValue`, which Swift seeds randomly per process, so
    /// a title's placeholder changed colour from one launch to the next. FNV-1a
    /// over the UTF-8 bytes is stable across launches and devices.
    nonisolated static func posterGradientIndex(for title: String, count: Int) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in title.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return Int(hash % UInt64(count))
    }
}

// MARK: - Color hex init
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
