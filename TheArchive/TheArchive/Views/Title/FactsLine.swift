import SwiftUI

/// A title's price, formats and scores in one line, which opens its prices.
struct FactsLine: View {
    let facts: TitleFacts
    let isWorthBuying: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 22) {
                Text(facts.isGone ? "No longer sold" : facts.priceText ?? "Prices")
                    .font(ArchiveTheme.bodyFont(size: 28).weight(.bold))
                    .foregroundColor(isWorthBuying || facts.isAtLowest ? ArchiveTheme.accent : ArchiveTheme.textPrimary)
                if facts.isAtLowest {
                    Text("LOWEST EVER")
                        .font(ArchiveTheme.monoFont(size: 18).weight(.bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .background(ArchiveTheme.accent)
                }
                if !details.isEmpty {
                    Text(details)
                        .font(ArchiveTheme.captionFont())
                        .foregroundColor(ArchiveTheme.textPrimary.opacity(0.75))
                        .minimumScaleFactor(0.75)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(ArchiveTheme.textMuted)
                    .accessibilityHidden(true)
            }
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(ArchiveRowFocusStyle())
        .accessibilityHint("Shows every price it has had.")
    }

    private var details: String {
        var parts = facts.formats
        if let rating = facts.imdbRating { parts.append("IMDb " + rating.formatted(.number.precision(.fractionLength(1)))) }
        if let tomatoes = facts.tomatoes { parts.append("RT \(tomatoes)%") }
        if facts.oscars > 0 { parts.append(facts.oscars == 1 ? "1 Oscar" : "\(facts.oscars) Oscars") }
        return parts.joined(separator: " · ")
    }
}
