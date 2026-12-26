import SwiftUI
import UIKit

/// The collection's posters drifting by, for a room to look at.
struct PosterWallView: View {
    /// What to hang, shuffled already.
    let titles: [LibraryItem]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var hasFocus: Bool
    @State private var drifts = false

    private static let rows = 3
    private static let spacing: CGFloat = 14
    private static let size = CGSize(width: 232, height: 348)
    /// One more than fits across the screen.
    private static let fewest = 9

    var body: some View {
        ZStack {
            ArchiveTheme.background.ignoresSafeArea()
            VStack(spacing: Self.spacing) {
                ForEach(0..<Self.rows, id: \.self) { row($0) }
            }
            .fixedSize()
            .frame(width: 1920, height: 1080)
            .clipped()
            .ignoresSafeArea()
        }
        .focusable()
        .focused($hasFocus)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your posters")
        .onAppear {
            DispatchQueue.main.async {
                hasFocus = true
                guard !reduceMotion else { return }
                drifts = true
                // The posters keep moving, so the picture cannot burn in.
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// Twice the same posters side by side. Once the first half is off the
    /// screen it starts over, which cannot be seen.
    private func row(_ number: Int) -> some View {
        let posters = Self.hang(titles, in: number)
        let length = CGFloat(posters.count) * (Self.size.width + Self.spacing)
        let goesLeft = number.isMultiple(of: 2)
        return HStack(spacing: Self.spacing) {
            ForEach(Array((posters + posters).enumerated()), id: \.offset) { _, item in
                PosterImage(artworkURL: item.artworkURL, title: item.title, size: Self.size)
            }
        }
        .frame(width: length * 2, alignment: .leading)
        .offset(x: drifts == goesLeft ? -length : 0)
        .animation(drifts ? .linear(duration: Double(posters.count) * 9).repeatForever(autoreverses: false) : nil,
                   value: drifts)
        .frame(width: 1920, alignment: .leading)
    }

    /// Every third title, over again where there are few.
    private static func hang(_ titles: [LibraryItem], in row: Int) -> [LibraryItem] {
        let own = titles.count < rows ? titles
            : titles.prefix(rows * 14).enumerated().filter { $0.offset % rows == row }.map(\.element)
        guard !own.isEmpty else { return [] }
        return (0..<max(own.count, fewest)).map { own[$0 % own.count] }
    }
}
