import SwiftUI

/// The collection in numbers.
struct StatsView: View {
    let stats: CollectionStats
    @FocusState private var hasFocus: Bool

    var body: some View {
        ArchivePage(title: "Your Collection in Numbers", detail: summary) {
            VStack(alignment: .leading, spacing: 44) {
                HStack(alignment: .top, spacing: 0) {
                    figure(String(stats.films), stats.films == 1 ? "Film" : "Films")
                    figure(String(stats.shows), stats.shows == 1 ? "TV show" : "TV shows")
                    figure(stats.total > 0 ? "\(stats.watched * 100 / stats.total)%" : "–", "Watched")
                    figure(stats.minutes > 0 ? "\((stats.minutes / 60).formatted()) h" : "–", "Of film")
                    figure(stats.priced > 0 ? stats.money(stats.value) : "–", "Worth today")
                    if stats.paid > 0 { figure(stats.money(stats.paid), "You paid") }
                    if stats.oscarWinners > 0 { figure(String(stats.oscarWinners), "Oscar winners") }
                }
                HStack(alignment: .top, spacing: 70) {
                    bars("By decade", stats.decades)
                    bars("Top genres", stats.genres)
                    VStack(alignment: .leading, spacing: 40) {
                        bars("Formats", stats.formats)
                        if !stats.directors.isEmpty { bars("Directors", Array(stats.directors.prefix(5))) }
                    }
                }
            }
            // Nothing here to press. It takes focus so that Back leads back.
            .focusable()
            .focused($hasFocus)
        }
        .onAppear { DispatchQueue.main.async { hasFocus = true } }
    }

    private var summary: String {
        guard stats.total > 0 else { return "Add some titles you own to see them counted here." }
        return stats.priced < stats.total
            ? "What you own. Prices are known for \(stats.priced) of \(stats.total) titles so far."
            : "What you own, at today’s prices in the store."
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(ArchiveTheme.titleFont(size: 54))
                .foregroundColor(ArchiveTheme.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            ArchiveSectionLabel(label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func bars(_ name: String, _ bars: [CollectionStats.Bar]) -> some View {
        let most = CGFloat(bars.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 12) {
            ArchiveSectionLabel(name)
                .padding(.bottom, 4)
            if bars.isEmpty {
                Text("Still being looked up")
                    .font(ArchiveTheme.calloutFont())
                    .foregroundColor(ArchiveTheme.textMuted)
            }
            ForEach(bars) { bar in
                HStack(spacing: 14) {
                    Text(bar.name)
                        .foregroundColor(ArchiveTheme.textPrimary)
                        .lineLimit(1)
                        .frame(width: 200, alignment: .leading)
                    GeometryReader { space in
                        Rectangle()
                            .fill(ArchiveTheme.accent)
                            .frame(width: max(3, space.size.width * CGFloat(bar.count) / most))
                    }
                    .frame(height: 16)
                    Text(String(bar.count))
                        .foregroundColor(ArchiveTheme.textMuted)
                        .frame(width: 60, alignment: .trailing)
                }
                .font(ArchiveTheme.monoFont(size: 22))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
