import Charts
import SwiftUI

/// Every price a title has had, and the price its owner-to-be would buy it at.
struct PricesView: View {
    let title: iTunesResult
    let facts: TitleFacts

    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var factsVM: FactsViewModel

    private enum Target: Hashable { case none, amount(Double), done }
    @FocusState private var focus: Target?
    @Environment(\.dismiss) private var dismiss

    @State private var history: PriceService.History? = nil
    @State private var isLoading = true

    private var actions: TitleActions {
        TitleActions(title: title, library: libraryVM, watchlists: watchlistVM)
    }
    private var isOwned: Bool { actions.item != nil && !actions.isWanted }

    var body: some View {
        ArchivePage(title: title.title, detail: summary) {
            HStack(alignment: .top, spacing: 60) {
                figures
                    .frame(width: 380, alignment: .leading)
                chart
                    .frame(maxWidth: .infinity)
                    .frame(height: 440)
            }

            if isOwned {
                Button { dismiss() } label: { ArchiveButtonLabel(title: "Done", isFilled: true) }
                    .buttonStyle(.archiveLabel(isFilled: true))
                    .focused($focus, equals: .done)
                    .padding(.top, 40)
            } else {
                targets
                    .padding(.top, 34)
            }

            Spacer(minLength: 0)
            Text("Price history from CheapCharts, for HD and 4K.")
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
        }
        .task {
            history = await factsVM.priceHistory(of: title.id, type: title.type)
            isLoading = false
        }
    }

    private var lowest: PricePoint? { history?.lowest ?? facts.lowest }

    private var summary: String {
        guard let price = facts.price else { return "Not for sale in your country’s store right now." }
        guard let lowest else { return "The price today." }
        if price <= lowest.price { return "It has never cost less than it does today." }
        return "It has been \(facts.money(price - lowest.price)) cheaper than it is today."
    }

    // MARK: - Figures

    private var figures: some View {
        VStack(alignment: .leading, spacing: 26) {
            figure("Today", facts.priceText ?? "–", size: 60)
            if let lowest {
                figure("Lowest ever", facts.money(lowest.price),
                       detail: lowest.day?.formatted(.dateTime.day().month(.abbreviated).year()))
            }
            if let highest = history?.highest ?? facts.highest { figure("Highest", facts.money(highest)) }
            if let bundle = facts.bundle, let price = bundle.price {
                figure("Also in a bundle", facts.money(price), detail: bundle.name)
            }
            if isOwned, let paid = actions.item?.holding.pricePaid { figure("You paid", facts.money(paid)) }
        }
    }

    private func figure(_ label: String, _ value: String, detail: String? = nil, size: CGFloat = 34) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ArchiveSectionLabel(label)
            Text(value)
                .font(ArchiveTheme.titleFont(size: size))
                .foregroundColor(size > 40 ? ArchiveTheme.accent : ArchiveTheme.textPrimary)
            if let detail {
                Text(detail)
                    .font(ArchiveTheme.captionFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Chart

    private struct Step: Identifiable {
        let id: Int
        let day: Date
        let price: Double
    }

    /// The prices with today's at the end, so the line reaches the edge.
    private var steps: [Step] {
        var steps = (history?.points ?? []).enumerated().compactMap { i, point in
            point.day.map { Step(id: i, day: $0, price: point.price) }
        }
        if let price = facts.price ?? steps.last?.price, !steps.isEmpty {
            steps.append(Step(id: steps.count, day: Date(), price: price))
        }
        return steps
    }

    @ViewBuilder
    private var chart: some View {
        let steps = steps
        if steps.count > 1 {
            Chart {
                ForEach(steps) { step in
                    LineMark(x: .value("Day", step.day), y: .value("Price", step.price))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(ArchiveTheme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 3))
                }
                if let target = actions.item?.holding.targetPrice {
                    RuleMark(y: .value("Your price", target))
                        .foregroundStyle(ArchiveTheme.textPrimary.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [10, 8]))
                }
            }
            .chartYScale(domain: 0...((steps.map(\.price).max() ?? 1) * 1.08))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisGridLine().foregroundStyle(ArchiveTheme.border)
                    AxisValueLabel()
                        .font(ArchiveTheme.monoFont(size: 20))
                        .foregroundStyle(ArchiveTheme.textMuted)
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                    AxisGridLine().foregroundStyle(ArchiveTheme.border)
                    AxisValueLabel {
                        if let price = value.as(Double.self) {
                            Text(price.formatted(.currency(code: facts.currency ?? "USD").precision(.fractionLength(0))))
                                .font(ArchiveTheme.monoFont(size: 20))
                                .foregroundStyle(ArchiveTheme.textMuted)
                        }
                    }
                }
            }
            .accessibilityLabel("Prices over time")
        } else if isLoading {
            ProgressView()
                .tint(ArchiveTheme.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text(history == nil ? "Couldn’t get the past prices. Try again in a minute."
                                : "No past prices are known for this title.")
                .font(ArchiveTheme.calloutFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Target

    /// Prices the store has sales at, and the lowest this title has had.
    private var amounts: [Double] {
        let usual = [2.99, 4.99, 7.99, 9.99, 12.99, 14.99]
        let current = [lowest?.price, actions.item?.holding.targetPrice].compactMap { $0 }
        // Above today's price there is nothing to wait for.
        let below = usual.filter { $0 <= (facts.price ?? .infinity) }
        return Set(below + current).sorted()
    }

    private var targets: some View {
        let target = actions.item?.holding.targetPrice
        return VStack(alignment: .leading, spacing: 14) {
            ArchiveSectionLabel("Buy it at")
            HStack(spacing: 20) {
                choice("Its lowest", nil, isOn: actions.isWanted && target == nil)
                    .focused($focus, equals: Target.none)
                ForEach(amounts, id: \.self) { amount in
                    choice(facts.money(amount), amount, isOn: target == amount)
                        .focused($focus, equals: .amount(amount))
                }
            }
            Text(actions.isWanted
                 ? "Its price turns gold on your Wanted shelf when it gets there."
                 : "Choosing a price puts it on your Wanted shelf.")
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
        }
        .focusSection()
    }

    private func choice(_ text: String, _ amount: Double?, isOn: Bool) -> some View {
        Button {
            if !actions.isWanted { _ = actions.toggleWanted() }
            actions.update { $0.targetPrice = amount }
        } label: {
            ArchiveChoiceLabel(text: text, isOn: isOn)
        }
        .buttonStyle(.archiveLabel(isFilled: isOn))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
