import CoreImage.CIFilterBuiltins
import SwiftUI

/// Shows where a phone or a computer can add titles to the library or save it,
/// and how an import is going.
struct PhoneView: View {
    @EnvironmentObject var libraryVM: LibraryViewModel
    @EnvironmentObject var watchlistVM: WatchlistViewModel
    @EnvironmentObject var factsVM: FactsViewModel
    @EnvironmentObject var importVM: ImportViewModel
    @Environment(\.dismiss) private var dismiss

    private enum Target: Hashable { case done, tryAgain }
    @FocusState private var focus: Target?
    @StateObject private var link = PhoneLink()

    var body: some View {
        ArchivePage(title: "Import and Export",
                    detail: "Add a list of titles from your phone or computer, or save your library there.") {
            HStack(alignment: .top, spacing: 80) {
                address
                    .frame(width: 520)
                VStack(alignment: .leading, spacing: 24) {
                    step("1", "Point your phone’s camera at the code, or type the address into a browser. It has to be on the same Wi-Fi as this Apple TV.")
                    step("2", "Paste titles, or links from CheapCharts, one to a line. You can also choose a file, such as a Letterboxd export.")
                    step("3", "Keep this page open until the TV has your list. After that the import carries on by itself.")
                    if let progress = importVM.progress {
                        status(progress)
                            .padding(.top, 16)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 20)
            HStack(spacing: 24) {
                Button { dismiss() } label: { ArchiveButtonLabel(title: "Done", isFilled: true) }
                    .buttonStyle(.archiveLabel(isFilled: true))
                    .focused($focus, equals: .done)
                if link.state == .failed || importVM.failure != nil {
                    Button(action: tryAgain) { ArchiveButtonLabel(title: "Try Again", systemImage: "arrow.clockwise") }
                        .buttonStyle(.archiveLabel())
                        .focused($focus, equals: .tryAgain)
                }
            }
        }
        .onAppear {
            link.onImport = { importVM.start($0, isWanted: $1) }
            link.export = {
                LibraryFile.export(libraryVM.sortedTitles, lists: watchlistVM.watchlists, facts: factsVM.facts)
            }
            link.start()
        }
        .onDisappear { link.stop() }
    }

    private func tryAgain() {
        if link.state == .failed { link.start() }
        importVM.resume()
        focus = .done
    }

    @ViewBuilder
    private var address: some View {
        switch link.state {
        case .starting:
            ProgressView()
                .tint(ArchiveTheme.accent)
                .frame(width: 520, height: 440)
        case .failed:
            Text("Couldn’t open a page for your phone. Check that this Apple TV is on your network.")
                .font(ArchiveTheme.calloutFont())
                .foregroundColor(ArchiveTheme.textMuted)
                .frame(width: 520, height: 440)
        case .ready(let url):
            VStack(spacing: 20) {
                if let code = Self.code(for: url) {
                    Image(decorative: code, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 380, height: 380)
                        .padding(30)
                        .background(Color.white, ignoresSafeAreaEdges: [])
                }
                Text(url.absoluteString)
                    .font(ArchiveTheme.bodyFont(size: 26).weight(.bold))
                    .foregroundColor(ArchiveTheme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
    }

    private static func code(for url: URL) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }

    private func step(_ number: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(number)
                .font(ArchiveTheme.titleFont(size: 36))
                .foregroundColor(ArchiveTheme.accent)
                .frame(width: 30)
            Text(text)
                .font(ArchiveTheme.bodyFont(size: 26))
                .foregroundColor(ArchiveTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func status(_ progress: ImportViewModel.Progress) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ArchiveSectionLabel(progress.isFinished ? "Import finished" : "Importing")
            ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                .tint(ArchiveTheme.accent)
            Text(words(progress))
                .font(ArchiveTheme.calloutFont())
                .foregroundColor(ArchiveTheme.textPrimary)
            if !progress.missed.isEmpty {
                Text("Not found, or more than one fits: " + progress.missed.prefix(8).joined(separator: ", ")
                     + (progress.missed.count > 8 ? " and \(progress.missed.count - 8) more" : ""))
                    .font(ArchiveTheme.captionFont())
                    .foregroundColor(ArchiveTheme.textMuted)
                    .lineLimit(4)
            }
        }
    }

    private func words(_ progress: ImportViewModel.Progress) -> String {
        if importVM.failure != nil { return "Stopped at \(progress.done) of \(progress.total): the store can’t be reached." }
        var text = "\(progress.done) of \(progress.total) looked up, \(progress.added) added"
        if progress.known > 0 { text += ", \(progress.known) you had already" }
        return text + "."
    }
}
