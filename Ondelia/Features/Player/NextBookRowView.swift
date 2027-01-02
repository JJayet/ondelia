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

/// "Next: <audiobook>", opening Up Next: in the player when the audiobook is about to end, and
/// under its chapters at any time.
///
/// Equatable on the audiobook and presented with `.equatable()`, so that `PlayerSlot`, which
/// follows the playback position, does not run this one: it redraws when the Library, the
/// Collections or Up Next change, which is when the answer can.
struct NextBookRowView: View, Equatable {
    /// One centred line under the player's controls, or the last row of the chapters.
    enum Style { case line, footer }

    let audiobook: AudiobookModel
    private let style: Style
    private let audiobookID: UUID
    @State private var showingUpNext = false
    @Environment(\.playerRouter) private var playerRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(audiobook: AudiobookModel, style: Style = .line) {
        self.audiobook = audiobook
        self.style = style
        self.audiobookID = audiobook.id
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID
    }

    var body: some View {
        // There with nothing next too: the sheet goes with what presents it, and the last audiobook
        // taken out of it can still be put back.
        ZStack {
            if let next = AudiobookManager.shared.upNextEntry(after: audiobook) {
                // Opens the whole list rather than starting the book: one tap would abandon the
                // book playing, with no way to see or reorder what came after.
                Button {
                    withHapticFeedback { showUpNext() }
                } label: {
                    Group {
                        if style == .footer { footer(next) } else { line(next) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.nextBookRow)
            }
        }
        .sheet(isPresented: $showingUpNext) { UpNextView(onOpen: nil).takesOwnTextSize() }
    }

    private func showUpNext() {
        guard playerRouter?.hasUpNextPage == true else {
            showingUpNext = true
            return
        }
        // Over the player, the chapters go with it.
        if playerRouter?.presented == nil { dismiss() }
        playerRouter?.openUpNext()
    }
}

extension NextBookRowView {
    @ViewBuilder
    private func cover(_ next: LibraryEntry, size: CGFloat) -> some View {
        switch next {
        case .book(let book): CoverArtView(audiobook: book, size: size, cornerRadius: size / 5, shadowOpacity: 0.3)
        case .server(let item): AudiobookShelfCover(item: item.id, title: item.title, size: size, cornerRadius: size / 5)
        }
    }

    private func title(_ next: LibraryEntry) -> String {
        next.title.isEmpty ? AudiobookModel.unknownTitle : next.title
    }

    private func line(_ next: LibraryEntry) -> some View {
        HStack(spacing: 10) {
            cover(next, size: 30).accessibilityHidden(true)
            Text(String(format: NSLocalizedString("Next: %@", comment: "Player: next queued book"), title(next)))
                .scaledFont(14, weight: .semibold)
                .lineLimit(1)
            Image(systemName: "chevron.right")
                .scaledSymbol(11, weight: .semibold)
                .foregroundStyle(Color.quietText)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 44)
    }

    private var change: String { NSLocalizedString("Change", comment: "Chapters sheet: choose what plays next") }

    private func footer(_ next: LibraryEntry) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return HStack(spacing: 12) {
            // Larger text needs its room, and "Change" would break in two: an arrow stands for it.
            if !isLarge { cover(next, size: 44).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(NSLocalizedString("After This Book", comment: "Chapters sheet: over the audiobook that plays next"))
                    .scaledFont(12.5)
                    .foregroundStyle(Color.quietText)
                Text(title(next)).scaledFont(15, weight: .semibold)
            }
            .wrapsWhenLarge()
            .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if isLarge {
                    Image(systemName: "chevron.right").accessibilityLabel(change)
                } else {
                    Text(change)
                }
            }
            .scaledFont(14, weight: .semibold)
            .accentText()
        }
        // It stays under the chapters: past this size, it would leave them no room.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { SheetHairline() }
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
