import SwiftUI

// Film-strip divider: ◆ ◆ ◆ between muted dashes.
// Ports .film-strip-divider from archive.html (lines 112-128).
struct FilmStripDivider: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("◆ ◆ ◆")
                .font(ArchiveTheme.monoFont(size: 10))
                .foregroundColor(ArchiveTheme.border)
                .kerning(3)
                .frame(maxWidth: .infinity)
            Text("◆ ◆ ◆")
                .font(ArchiveTheme.monoFont(size: 10))
                .foregroundColor(ArchiveTheme.border)
                .kerning(3)
                .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 6)
    }
}

// Barbershop-stripe bar used atop the modal slate header.
// Ports .modal-slate::before from archive.html (lines 1103-1117).
struct BarbershopStripe: View {
    var body: some View {
        GeometryReader { geo in
            let stripe: CGFloat = 20
            let gap: CGFloat = 10
            let period = stripe + gap
            let count = Int(geo.size.width / period) + 2
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { _ in
                    Rectangle().fill(ArchiveTheme.accent2).frame(width: stripe)
                    Rectangle().fill(Color.clear).frame(width: gap)
                }
            }
        }
        .frame(height: 4)
    }
}

// Film-perforation strip for divider bars.
// Ports .modal-poster-strip from archive.html (lines 1236-1246).
struct PerforationStrip: View {
    var body: some View {
        GeometryReader { geo in
            let stripe: CGFloat = 14
            let gap: CGFloat = 4
            let period = stripe + gap
            let count = Int(geo.size.width / period) + 2
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { _ in
                    Rectangle().fill(ArchiveTheme.border).frame(width: stripe)
                    Rectangle().fill(Color.clear).frame(width: gap)
                }
            }
        }
        .frame(height: 6)
    }
}

// Section title with gold underline accent, like archive.html .topbar-view-title + .topbar-underline.
struct SectionTitle: View {
    let title: String
    let meta: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(ArchiveTheme.titleFont(size: 44))
                .foregroundColor(ArchiveTheme.textPrimary)
            Rectangle()
                .fill(ArchiveTheme.accent)
                .frame(width: 64, height: 2)
            if let meta {
                Text(meta)
                    .font(ArchiveTheme.captionFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .kerning(2)
                    .padding(.top, 2)
            }
        }
    }
}

// Full-screen grain overlay (ports body::after from archive.html, lines 42-54).
// Uses a deterministic CG noise image so we avoid bundling an asset.
struct GrainOverlay: View {
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 2
            var rng = SplitMix64(seed: 0xA1C9E2)
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = 0
                while x < size.width {
                    let v = Double(rng.nextUnitFloat())
                    if v > 0.55 {
                        let opacity = 0.10 + (v - 0.55) * 0.6
                        ctx.fill(
                            Path(CGRect(x: x, y: y, width: step, height: step)),
                            with: .color(Color.white.opacity(opacity))
                        )
                    }
                    x += step
                }
                y += step
            }
        }
        .opacity(0.04)
        .blendMode(.overlay)
        .allowsHitTesting(false)
    }
}

// Small deterministic RNG so grain pattern is stable per launch without bundling.
private struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { self.state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func nextUnitFloat() -> Float {
        Float(next() >> 40) / Float(1 << 24)
    }
}

// Focus treatment for tvOS buttons in the archival palette.
//
// The default tvOS focus effect paints a bright system-yellow rounded box over
// the control, which reads as a rendering error against the sepia and gold
// theme. This replaces it with a gold border and a subtle lift, so focus is
// still obvious from across a room without breaking the palette.
//
// `ring` defaults to gold. Pass a light colour for gold-filled buttons, where
// a gold ring on a gold fill is invisible and focus could not be seen at all.
struct ArchiveFocusButtonStyle: ButtonStyle {
    var ring: Color = ArchiveTheme.accent
    var cornerRadius: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        FocusBody(configuration: configuration, ring: ring, cornerRadius: cornerRadius)
    }

    // isFocused is read in a View rather than on the style itself, so it
    // tracks the button that is actually being drawn.
    private struct FocusBody: View {
        let configuration: ButtonStyleConfiguration
        let ring: Color
        let cornerRadius: CGFloat
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(ring, lineWidth: isFocused ? 3 : 0)
                )
                .shadow(color: .black.opacity(isFocused ? 0.5 : 0), radius: 12, y: 6)
                // A click gives a small press-in, so a selection on the remote
                // registers on screen even when it changes nothing else.
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.06 : 1.0))
                .animation(.easeOut(duration: 0.15), value: isFocused)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }
}

// Focus treatment for poster cards in every grid: Library, Add Titles and
// Search results.
//
// Those grids used `.plain`, whose tvOS focus effect is a slight lift with no
// colour, so the focused poster was hard to pick out from across a room and
// did not match the gold focus used by every other control. This follows the
// design spec: a 1.08x lift, a gold ring and a gold glow. Grids leave at least
// 20pt between cards so the lift never overlaps a neighbour.
struct ArchivePosterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PosterBody(configuration: configuration)
    }

    private struct PosterBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .overlay(
                    Rectangle()
                        .strokeBorder(ArchiveTheme.accent, lineWidth: isFocused ? 3 : 0)
                )
                .shadow(color: ArchiveTheme.accent.opacity(isFocused ? 0.4 : 0), radius: 12)
                .scaleEffect(configuration.isPressed ? 1.04 : (isFocused ? 1.08 : 1.0))
                .animation(.easeOut(duration: 0.18), value: isFocused)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }
}

// Spacing for the poster grids, shared so every grid leaves room for the
// focus lift above. 220pt cards with 20pt gaps fit five columns beside the
// Library's sidebar and seven across the full width of Search. Cards sit at
// the leading edge of their columns, so the first one lines up with the
// controls above the grid.
enum ArchiveGrid {
    static let columns = [GridItem(.adaptive(minimum: 220), spacing: 20, alignment: .topLeading)]
    static let rowSpacing: CGFloat = 40
}

// Gold-filled label for a screen's main action, such as Done or Search Apple
// TV. Pair it with ArchiveFocusButtonStyle and a textPrimary ring: a gold ring
// is invisible against the fill.
struct ArchiveFilledLabel: View {
    let title: String
    var systemImage: String? = nil

    var body: some View {
        Group {
            if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .font(ArchiveTheme.bodyFont(size: 20).weight(.bold))
        .foregroundColor(.black)
        .padding(.horizontal, 32)
        .padding(.vertical, 14)
        .background(ArchiveTheme.accent)
        .cornerRadius(6)
    }
}

// Focus treatment for full-width rows, such as the watchlist sidebar.
//
// Unlike ArchiveFocusButtonStyle this does not scale the row: a full-width row
// that grows on focus pushes against its container and makes the selection
// fill and the focus ring drift apart. The ring is drawn on the same rounded
// shape and inset as the row's own fill, so the two sit exactly together.
struct ArchiveRowFocusStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(ArchiveTheme.accent, lineWidth: isFocused ? 3 : 0)
                )
                .opacity(configuration.isPressed ? 0.8 : 1)
                .animation(.easeOut(duration: 0.12), value: isFocused)
        }
    }
}

// App wordmark: "The Archivist" in Playfair italic gold over a letterspaced
// Courier tagline. Recovered from the sign-in screen, which was removed along
// with Sign in with Apple, taking the app's only branding with it.
struct ArchiveWordmark: View {
    var titleSize: CGFloat = 48
    var taglineSize: CGFloat = 16
    var alignment: HorizontalAlignment = .trailing

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            Text("The Archivist")
                .font(ArchiveTheme.titleFont(size: titleSize))
                .foregroundColor(ArchiveTheme.accent)
            Text("YOUR PERSONAL COLLECTION")
                .font(ArchiveTheme.monoFont(size: taglineSize))
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(3)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("The Archivist, your personal collection")
    }
}
