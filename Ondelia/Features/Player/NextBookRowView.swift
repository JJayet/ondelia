import LibraryModels
import SwiftUI

extension AudiobookManager {
    /// What starts when `book` ends, the same way `handlePlaybackEnded` decides it: a
    /// collection playing back to back names the next book; otherwise the head of Up Next,
    /// unless that is this book. A server series can name one that has not joined the Library.
    func upNextEntry(after book: AudiobookModel) -> LibraryEntry? {
        if let chained = nextEntry(after: book) { return chained }
        guard let next = PlayQueue.shared.books(in: audiobooks).first, next.id != book.id else { return nil }
        return .book(next)
    }
}

/// One row of the player's up-next list: a small leading marker, a title, a duration.
struct UpNextRow<Leading: View>: View {
    let title: String
    let trailing: String
    let leading: Leading

    init(title: String, trailing: String, @ViewBuilder leading: () -> Leading) {
        self.title = title
        self.trailing = trailing
        self.leading = leading()
    }

    var body: some View {
        HStack(spacing: 12) {
            leading

            Text(title)
                .scaledFont(14, weight: .semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 8)

            Text(trailing)
                .scaledFont(12)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 46)
        .glassCard(cornerRadius: 18)
        .contentShape(Rectangle())
    }
}

/// "Next: <audiobook>" in the player, opening Up Next.
///
/// Equatable on the audiobook and presented with `.equatable()`, so the player's 4 Hz body does
/// not run this one: it redraws when the Library, the Collections or Up Next change, which is
/// when the answer can.
struct NextBookRowView: View, Equatable {
    let audiobook: AudiobookModel
    private let audiobookID: UUID
    @Binding var showingQueue: Bool

    init(audiobook: AudiobookModel, showingQueue: Binding<Bool>) {
        self.audiobook = audiobook
        self.audiobookID = audiobook.id
        self._showingQueue = showingQueue
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID
    }

    var body: some View {
        if let next = AudiobookManager.shared.upNextEntry(after: audiobook) {
            // Opens the whole queue rather than starting the book: one tap would abandon the
            // book playing, with no way to see or reorder what came after.
            Button {
                withHapticFeedback { showingQueue = true }
            } label: {
                UpNextRow(
                    title: String(
                        format: NSLocalizedString("Next: %@", comment: "Player: next queued book"),
                        next.title.isEmpty ? AudiobookModel.unknownTitle : next.title
                    ),
                    trailing: next.duration.hoursMinutesFormatted
                ) {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// Tells the Up Next tip whether there is anything to show, in every layout of the player.
struct NextEntryTipUpdater: View, Equatable {
    let audiobook: AudiobookModel
    private let audiobookID: UUID

    init(audiobook: AudiobookModel) {
        self.audiobook = audiobook
        self.audiobookID = audiobook.id
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID
    }

    var body: some View {
        Color.clear
            .onChange(of: AudiobookManager.shared.upNextEntry(after: audiobook)?.id, initial: true) { _, id in
                QueueTip.hasNext = id != nil
            }
    }
}
