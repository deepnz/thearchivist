import SwiftUI
import UIKit

/// The collection's posters drifting by, for a room to look at.
struct PosterWallView: View {
    /// Shuffled once, when the wall opens. The page behind it is drawn again
    /// now and then, and the posters must not change places with that.
    @State private var titles: [LibraryItem]
    @State private var opened = Date()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var hasFocus: Bool

    private static let rows = 3
    /// Points a second: a poster takes nine seconds to pass.
    private static let speed = 27.0

    init(titles: [LibraryItem]) {
        _titles = State(initialValue: titles.shuffled())
    }

    var body: some View {
        ZStack {
            ArchiveTheme.background.ignoresSafeArea()
            // Placed by the clock rather than by one endless animation, which
            // also took hold of the posters' first layout and left the wall empty.
            TimelineView(.animation(paused: reduceMotion)) { context in
                let distance = reduceMotion ? 0 : context.date.timeIntervalSince(opened) * Self.speed
                VStack(alignment: .leading, spacing: PosterRow.spacing) {
                    ForEach(0..<Self.rows, id: \.self) { number in
                        let row = PosterRow(titles: Self.hang(titles, in: number))
                        let passed = distance.truncatingRemainder(dividingBy: max(row.length, 1))
                        row.equatable()
                            .offset(x: number.isMultiple(of: 2) ? -passed : passed - row.length)
                    }
                }
                .frame(width: 1920, height: 1080, alignment: .topLeading)
                .clipped()
            }
            .ignoresSafeArea()
        }
        .focusable()
        .focused($hasFocus)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your posters")
        .onAppear {
            DispatchQueue.main.async { hasFocus = true }
            // The posters keep moving, so the picture cannot burn in.
            UIApplication.shared.isIdleTimerDisabled = !reduceMotion
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// Every third title, over again where there are few.
    private static func hang(_ titles: [LibraryItem], in row: Int) -> [LibraryItem] {
        let own = titles.count < rows ? titles
            : titles.prefix(rows * 14).enumerated().filter { $0.offset % rows == row }.map(\.element)
        guard !own.isEmpty else { return [] }
        return (0..<max(own.count, PosterRow.fewest)).map { own[$0 % own.count] }
    }
}

/// The same posters twice, side by side. Once the first half has gone by, it
/// starts over, which cannot be seen.
private struct PosterRow: View, Equatable {
    let titles: [LibraryItem]

    static let spacing: CGFloat = 14
    private static let size = CGSize(width: 232, height: 348)
    /// One more than fits across the screen.
    static let fewest = 9

    /// From a poster to the same one again.
    var length: Double { Double(titles.count) * Double(Self.size.width + Self.spacing) }

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(Array((titles + titles).enumerated()), id: \.offset) { _, item in
                PosterImage(artworkURL: item.artworkURL, title: item.title, size: Self.size)
            }
        }
    }

    nonisolated static func == (a: PosterRow, b: PosterRow) -> Bool {
        a.titles.map(\.artworkURL) == b.titles.map(\.artworkURL)
    }
}
