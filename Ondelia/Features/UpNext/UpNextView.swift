import LibraryModels
import SwiftUI

/// What plays after the current audiobook, in order: the Collection's next volume when one chains,
/// then Up Next. A sheet on a phone (see `PlayerRouter.hasUpNextPage`), a page on iPad and Mac, where what
/// is playing stays on the left while the list scrolls on the right.
///
/// Rows are held and dragged; a Collection added whole is one of them, and a tap opens its page.
struct UpNextView: View {
    /// Opens the page of the audiobook tapped. Nil in the sheet, where a tap starts it now.
    let onOpen: ((AudiobookModel) -> Void)?
    var isSheet: Bool { onOpen == nil }

    // State is internal (not private) for UpNextView+Rows.swift.
    let queue = PlayQueue.shared
    let library = AudiobookManager.shared
    let audio = GlobalAudioManager.shared
    @State var removed: PlayQueue.Removed?
    @State var removedAt = Date.distantPast
    /// The rows come up one after another as the list opens; one put back later is there at once.
    @State var isEntering = true
    @Environment(\.playerRouter) var playerRouter
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        // Read once and handed down: each read goes through the whole library.
        let chained = audio.currentAudiobook.flatMap { library.nextEntry(after: $0) }
        let queued = queue.books(in: library.audiobooks).filter { $0.id != chained?.book?.id }
        let rows = queue.rows(queued)
        let entries = (chained.map { [$0] } ?? []) + queued.map(LibraryEntry.book)
        Group {
            if isSheet {
                sheetLayout(rows, chained: chained, summary: summary(entries))
            } else {
                pageLayout(rows, chained: chained, entries: entries)
            }
        }
        .overlay(alignment: .bottom) {
            if let removed { undoPill(removed) }
        }
        .task {
            try? await Task.sleep(for: .seconds(0.9))
            isEntering = false
        }
        .task(id: removed?.row.id) {
            guard removed != nil else { return }
            // Read out, it has to be found first.
            try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 30 : 7))
            guard !Task.isCancelled else { return }
            withAnimation { removed = nil }
        }
    }

    private func sheetLayout(_ rows: [PlayQueue.Row], chained: LibraryEntry?, summary: String?) -> some View {
        VStack(spacing: 0) {
            SheetHeader(subtitle: summary, closeIdentifier: AccessibilityIdentifiers.Player.upNextCloseButton) {
                Text(NSLocalizedString("Up Next", comment: "Section title for the play queue"))
                    .scaledFont(20, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
            }
            list(rows, chained: chained) {
                if let playing = audio.currentAudiobook { PlayingRow(audiobook: playing) }
            }
        }
        .listSheet()
    }

    private func pageLayout(_ rows: [PlayQueue.Row], chained: LibraryEntry?, entries: [LibraryEntry]) -> some View {
        WideColumns(leading: 360, spacing: 44) { width in
            column {
                now(entries, coverSize: width < 330 ? 84 : 118)
                if rows.count > 1 { reorderHint }
            }
        } secondary: {
            list(rows, chained: chained, showsRemove: true) { EmptyView() }
        } narrow: {
            list(rows, chained: chained) {
                now(entries, coverSize: 88)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 10, trailing: 16))
            }
        }
        .background(PageBackground())
        .navigationTitle(NSLocalizedString("Up Next", comment: "Section title for the play queue"))
        .navigationBarTitleDisplayMode(.large)
    }

    private func column(@ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Now

    /// The audiobook in the player, then how much there is to hear after it.
    private func now(_ entries: [LibraryEntry], coverSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let playing = audio.currentAudiobook {
                Text(NSLocalizedString("Now", comment: "Up Next: over the audiobook in the player"))
                    .scaledFont(14, weight: .semibold)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 9)
                LibraryHeroView(audiobook: playing, coverSize: coverSize) { onOpen?(playing) }
                    .padding(14)
                    .background(Color.calmFill, in: .rect(cornerRadius: 24))
            }
            if let summary = summary(entries) {
                Text(summary)
                    .scaledFont(16, weight: .semibold)
                    .padding(.top, audio.currentAudiobook == nil ? 0 : 18)
                    .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var reorderHint: some View {
        Text(NSLocalizedString(
            "Drag the handles to change the order. A Collection moves as one.", comment: "Up Next, beside the list"
        ))
        .scaledFont(14.5)
        .foregroundStyle(.secondary)
        .padding(.top, 5)
        .padding(.horizontal, 4)
    }

    /// "Then 8 books, 81h 54m", or "8 books · 81h 54m after this one" under the sheet's title.
    private func summary(_ entries: [LibraryEntry]) -> String? {
        guard !entries.isEmpty else {
            return audio.currentAudiobook == nil
                ? nil : NSLocalizedString("Nothing after this book.", comment: "Up Next: the list is empty")
        }
        let books = Self.countLabel(entries.count)
        let total = listeningTime(entries).hoursMinutesFormatted
        guard audio.currentAudiobook != nil else { return books + " · " + total }
        let format = isSheet
            ? NSLocalizedString("%@ · %@ after this one", comment: "Up Next: number of audiobooks and their length, after the one playing")
            : NSLocalizedString("Then %@, %@", comment: "Up Next: number of audiobooks after the one playing, and their length")
        return String(format: format, books, total)
    }

    static func countLabel(_ count: Int) -> String {
        String(format: NSLocalizedString("%d books", comment: "Number of books in a collection"), count)
    }

    func listeningTime(_ entries: [LibraryEntry]) -> TimeInterval {
        entries.reduce(0) { $0 + listeningTime($1) }
    }

    /// What is left to hear of it, or all of it when it was queued to be heard again.
    func listeningTime(_ entry: LibraryEntry) -> TimeInterval {
        guard let book = entry.book, !book.isFinished else { return entry.duration }
        return book.timeLeft
    }

    /// Now rather than in its turn.
    func play(_ book: AudiobookModel) {
        audio.loadAudiobook(book)
        audio.startPlaybackAfterOpeningBook()
        queue.remove(book)
        // Open already, the player follows the audiobook.
        if playerRouter?.presented == nil { playerRouter?.present(book) }
    }
}

/// Up Next as a tab of its own, in the sidebar of iPad and Mac.
struct UpNextTabView: View {
    @State private var book: AudiobookModel?
    @State private var sheet: BookActionSheet?
    @State private var resetting: AudiobookModel?
    @State private var deleting: AudiobookModel?

    var body: some View {
        NavigationStack {
            UpNextView {
                PageFlights.shared.open(.book($0.id))
                book = $0
            }
                .bookPage($book, sheet: $sheet, resetting: $resetting, deleting: $deleting)
        }
    }
}
