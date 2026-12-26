import SwiftUI

/// What someone keeps about a title they own: stars, discs, what it cost, when
/// they last watched it, and notes.
struct CopyView: View {
    let title: iTunesResult

    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var factsVM: FactsViewModel
    @Environment(\.dismiss) private var dismiss

    private enum Target: Hashable { case star(Int), disc(Disc), paid, paidToday, watchedToday, notes, done }
    @FocusState private var focus: Target?
    @State private var prompt: TextPrompt? = nil

    private var actions: TitleActions {
        TitleActions(title: title, library: libraryVM, watchlists: watchlistVM)
    }

    var body: some View {
        let holding = actions.item?.holding ?? Holding()
        let facts = factsVM.facts[title.id] ?? TitleFacts()

        ArchivePage(title: title.title, detail: "Your copy. Only you see this. It is kept in your iCloud.") {
            VStack(alignment: .leading, spacing: 30) {
                part("Your stars") {
                    ForEach(1...5, id: \.self) { star in
                        let isOn = star <= holding.stars ?? 0
                        Button { actions.rate(star) } label: {
                            Image(systemName: isOn ? "star.fill" : "star")
                                .font(.system(size: 38))
                                .foregroundColor(isOn ? ArchiveTheme.accent : ArchiveTheme.textMuted)
                                .frame(width: 72, height: 60)
                        }
                        .buttonStyle(ArchiveFocusButtonStyle())
                        .focused($focus, equals: .star(star))
                        .accessibilityLabel(star == 1 ? "1 star" : "\(star) stars")
                        .accessibilityAddTraits(star == holding.stars ? .isSelected : [])
                    }
                }

                part("Also on disc") {
                    ForEach(Disc.allCases, id: \.self) { disc in
                        let isOn = holding.discs.contains(disc)
                        Button { actions.toggle(disc) } label: {
                            ArchiveChoiceLabel(text: disc.title, isOn: isOn)
                        }
                        .buttonStyle(.archiveLabel(isFilled: isOn))
                        .focused($focus, equals: .disc(disc))
                        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
                    }
                }

                part("What you paid") {
                    Button { askForPrice(holding.pricePaid) } label: {
                        ArchiveChoiceLabel(text: holding.pricePaid.map(facts.money) ?? "Enter a Price",
                                           isOn: holding.pricePaid != nil)
                    }
                    .buttonStyle(.archiveLabel(isFilled: holding.pricePaid != nil))
                    .focused($focus, equals: .paid)
                    if let price = facts.price, price != holding.pricePaid {
                        Button { actions.update { $0.pricePaid = price } } label: {
                            ArchiveChoiceLabel(text: "Today’s Price, \(facts.money(price))", isOn: false)
                        }
                        .buttonStyle(.archiveLabel())
                        .focused($focus, equals: .paidToday)
                    }
                }

                part("Last watched") {
                    Button(action: watchedToday) {
                        ArchiveChoiceLabel(text: "Watched It Today", isOn: false)
                    }
                    .buttonStyle(.archiveLabel())
                    .focused($focus, equals: .watchedToday)
                    Text(holding.lastWatched.map { $0.formatted(.dateTime.day().month(.wide).year()) }
                         ?? (actions.item?.watched == true ? "Watched, some time ago" : "Not yet"))
                        .font(ArchiveTheme.bodyFont(size: 26))
                        .foregroundColor(ArchiveTheme.textPrimary)
                }

                part("Notes") {
                    Button { askForNotes(holding.notes) } label: {
                        Text(holding.notes ?? "Add a Note")
                            .font(ArchiveTheme.bodyFont(size: 24))
                            .foregroundColor(holding.notes == nil ? ArchiveTheme.textMuted : ArchiveTheme.textPrimary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .padding(18)
                            .frame(width: 1100, alignment: .leading)
                            .background(ArchiveTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ArchiveTheme.border, lineWidth: 1))
                    }
                    .buttonStyle(ArchiveRowFocusStyle())
                    .focused($focus, equals: .notes)
                }

                Button { dismiss() } label: { ArchiveButtonLabel(title: "Done", isFilled: true) }
                    .buttonStyle(.archiveLabel(isFilled: true))
                    .focused($focus, equals: .done)
                    // As wide as the page, or down from the notes leads nowhere.
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .focusSection()
            }
        }
        .textPrompt($prompt)
        .defaultFocus($focus, .star(actions.item?.holding.stars ?? 1), priority: .userInitiated)
    }

    private func part(_ name: String, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(alignment: .center, spacing: 20) {
            ArchiveSectionLabel(name)
                .frame(width: 300, alignment: .leading)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    private func watchedToday() {
        guard let item = actions.item else { return }
        libraryVM.update(item.id) {
            $0.watched = true
            $0.holding.lastWatched = Date()
        }
    }

    private func askForPrice(_ price: Double?) {
        prompt = TextPrompt(placeholder: "What you paid, such as 9.99",
                            text: price.map { String(format: "%.2f", $0) } ?? "", onDone: { text in
            // Left empty, it takes the price off again. Anything that is no
            // number changes nothing.
            let text = text.trimmingCharacters(in: .whitespaces)
            let price = Double(text.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." })
            guard text.isEmpty || price != nil else { return }
            actions.update { $0.pricePaid = price }
        })
    }

    private func askForNotes(_ notes: String?) {
        prompt = TextPrompt(placeholder: "Where it is, who gave it to you, which edition",
                            text: notes ?? "", onDone: { text in
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            actions.update { $0.notes = text.isEmpty ? nil : text }
        })
    }
}
