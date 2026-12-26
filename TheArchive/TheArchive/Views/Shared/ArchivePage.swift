import SwiftUI

/// A page over another one: a heading, a line under it, and its content.
struct ArchivePage<Content: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            ArchiveTheme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(ArchiveTheme.titleFont(size: 48))
                    .foregroundColor(ArchiveTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text(detail)
                    .font(ArchiveTheme.calloutFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .lineLimit(2)
                    .padding(.top, 6)
                content
                    .padding(.top, 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// A small heading over a part of a page.
struct ArchiveSectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(ArchiveTheme.captionFont())
            .foregroundColor(ArchiveTheme.textMuted)
            .kerning(3)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One of several things to choose from, marked when it is chosen.
struct ArchiveChoiceLabel: View {
    let text: String
    let isOn: Bool

    var body: some View {
        Text(text)
            .font(ArchiveTheme.bodyFont(size: 24).weight(isOn ? .bold : .regular))
            .foregroundColor(isOn ? .black : ArchiveTheme.textPrimary)
            .lineLimit(1)
            .padding(.horizontal, 22)
            .frame(height: 56)
            .background(isOn ? ArchiveTheme.accent : ArchiveTheme.surface)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ArchiveTheme.border, lineWidth: isOn ? 0 : 1))
            .cornerRadius(6)
    }
}
