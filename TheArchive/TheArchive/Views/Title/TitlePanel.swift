import SwiftUI

/// The right side of a title's page: whether it is in the library, and which
/// watchlists it is on.
///
/// Everything is one column, so filing a title takes Up, Down and a press. The
/// line at the foot says what a press will do, then what it did, which leaves
/// nothing to confirm and nothing to dismiss.
struct TitlePanel: View {
    let actions: TitleActions
    let focus: FocusState<TitleFocus?>.Binding
    let note: String
    /// Whether the note says what a press did, rather than what one will do.
    let isOutcome: Bool
    /// Whether a change is waiting to be saved because the last try failed.
    let isUnsaved: Bool

    let onLibrary: () -> Void
    let onList: (Watchlist) -> Void
    let onNewList: () -> Void
    let onTryAgain: () -> Void

    var body: some View {
        let isInLibrary = actions.item != nil

        VStack(alignment: .leading, spacing: 0) {
            Button(action: onLibrary) {
                ArchiveButtonLabel(title: isInLibrary ? "In Your Library" : "Add to Library",
                                   systemImage: isInLibrary ? "checkmark" : "plus",
                                   isFilled: !isInLibrary, expands: true)
            }
            .buttonStyle(.archiveLabel(isFilled: !isInLibrary))
            .focused(focus, equals: .library)
            .accessibilityHint(actions.libraryHint)
            .padding(24)

            Text("WATCHLISTS")
                .font(ArchiveTheme.captionFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .kerning(3)
                .padding(.horizontal, 32)
                .padding(.top, 10)
                .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(actions.watchlists.watchlists) { list in
                        let isOn = actions.isOn(list)
                        Button { onList(list) } label: {
                            row(list.name, icon: isOn ? "checkmark.circle.fill" : "circle",
                                tint: isOn ? ArchiveTheme.accent : ArchiveTheme.textMuted,
                                text: ArchiveTheme.textPrimary)
                        }
                        .buttonStyle(ArchiveRowFocusStyle())
                        .focused(focus, equals: .list(list.id))
                        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
                        .accessibilityHint(actions.hint(for: list))
                    }
                    Button(action: onNewList) {
                        row("New List", icon: "plus", tint: ArchiveTheme.accent, text: ArchiveTheme.accent)
                    }
                    .buttonStyle(ArchiveRowFocusStyle())
                    .focused(focus, equals: .newList)
                    .accessibilityHint(actions.newListHint)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
            .frame(maxHeight: .infinity)

            Rectangle()
                .fill(ArchiveTheme.border)
                .frame(height: 1)

            foot
                .padding(24)
                // Room for three lines, so the panel does not move as the
                // words change.
                .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        }
        .background(ArchiveTheme.surface)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ArchiveTheme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func row(_ name: String, icon: String, tint: Color, text: Color) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 32)
            Text(name)
                .font(ArchiveTheme.bodyFont(size: 26))
                .foregroundColor(text)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var foot: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !note.isEmpty || !isUnsaved {
                Text(note)
                    .font(ArchiveTheme.captionFont())
                    .foregroundColor(isOutcome ? ArchiveTheme.accent : ArchiveTheme.textMuted)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    // Each control says this itself, as its hint.
                    .accessibilityHidden(true)
            }
            if isUnsaved {
                Text("Not saved to iCloud yet.")
                    .font(ArchiveTheme.captionFont())
                    .foregroundColor(ArchiveTheme.accent2Text)
                Button(action: onTryAgain) {
                    ArchiveButtonLabel(title: "Try Again", systemImage: "arrow.clockwise", expands: true)
                }
                .buttonStyle(.archiveLabel())
                .focused(focus, equals: .tryAgain)
            }
        }
    }
}
