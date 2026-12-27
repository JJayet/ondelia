import LibraryModels
import SwiftUI
import TipKit

/// What there is to look through in an audiobook: its chapters and its bookmarks. The
/// player and the audiobook's page open the same sheet; on iPad and Mac the player keeps it in sight,
/// as a panel.
///
/// Equatable on the audiobook, and presented with `.equatable()`: whatever makes the player's body
/// run, this sheet is not rebuilt under the listener's finger.
struct BookContentsView: View, Equatable {
    enum Page { case chapters, bookmarks, text }

    let audiobook: AudiobookModel
    /// Beside the player rather than over it: there is nothing to close.
    let isPanel: Bool
    /// The audiobook's id, held as a value so `==` can read it off the main actor.
    private let audiobookID: UUID
    private let globalAudioManager = GlobalAudioManager.shared
    private let audiobookManager = AudiobookManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var page: Page
    @State private var showingAdd = false
    @State private var newTitle = ""
    @State private var newNote = ""
    /// Where the listener was when they tapped +, not where they finish typing.
    @State private var newTime: TimeInterval = 0
    
    init(audiobook: AudiobookModel, opensOn page: Page, isPanel: Bool = false) {
        self.audiobook = audiobook
        self.isPanel = isPanel
        self.audiobookID = audiobook.id
        _page = State(initialValue: page)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID
    }

    /// The panel stays as audiobooks go by, and one may have no chapters.
    private var shownPage: Page { isPanel && audiobook.chapters.isEmpty && page == .chapters ? .bookmarks : page }

    private var bookmarks: [BookmarkModel] {
        audiobook.bookmarks.sorted { $0.timestamp < $1.timestamp }
    }

    /// Where the new bookmark lands: the live position when this book is playing, otherwise
    /// where the book was left.
    private var bookmarkTime: TimeInterval {
        globalAudioManager.currentAudiobook?.id == audiobook.id
            ? globalAudioManager.getCurrentTime()
            : audiobook.currentPosition
    }

    private func addBookmark() {
        let time = newTime
        audiobookManager.createBookmark(
            for: audiobook,
            at: time,
            title: newTitle.isEmpty ? BookmarkModel.defaultTitle(at: time) : newTitle,
            note: newNote.isEmpty ? nil : newNote
        )
        newTitle = ""
        newNote = ""
    }
    
    /// The place belongs to this book, which is not necessarily the one playing: seeking alone
    /// would move that one.
    private func go(to time: TimeInterval) {
        globalAudioManager.loadAudiobook(audiobook)
        globalAudioManager.seek(to: time)
        if !isPanel { dismiss() }
    }

    var body: some View {
        if isPanel {
            contents
                .scrollContentBackground(.hidden)
                .background(Color.calmFill)
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
        } else {
            contents.listSheet()
        }
    }

    private var contents: some View {
        VStack(spacing: 0) {
            header
            switch shownPage {
            case .chapters:
                ChapterListView(audiobook: audiobook, followsPlayback: isPanel) { chapter in
                    go(to: chapter.startTime)
                    globalAudioManager.startPlaybackAfterOpeningBook()
                }
                // What plays next is about the audiobook playing.
                if globalAudioManager.currentAudiobook?.id == audiobook.id {
                    TipView(QueueTip()).padding(.horizontal)
                    NextBookRowView(audiobook: audiobook, style: .footer).equatable()
                }
            case .bookmarks:
                bookmarkList
                bookmarkFooter
            case .text:
                ReadAlongView(audiobook: audiobook).id(audiobook.id).padding(.horizontal, 10)
            }
        }
        .sheet(isPresented: $showingAdd) {
            BookmarkFormView(
                heading: NSLocalizedString("Add Bookmark", comment: "Add bookmark view title"),
                title: $newTitle, note: $newNote, onSave: addBookmark
            )
        }
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        if isPanel {
            tabs
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 12)
                .padding(.bottom, 4)
        } else {
            SheetHeader(subtitle: subtitle, closeIdentifier: AccessibilityIdentifiers.Player.contentsCloseButton) {
                tabs.padding(.leading, -12)
            }
        }
    }

    private var tabs: some View {
        var items: [GlidingTabs<Page>.Item] = []
        if !audiobook.chapters.isEmpty {
            items.append(.init(
                id: .chapters, name: NSLocalizedString("Chapters", comment: "Chapter list sheet title"),
                identifier: AccessibilityIdentifiers.Player.chaptersTab
            ))
        }
        items.append(.init(
            id: .bookmarks,
            name: "\(NSLocalizedString("Bookmarks", comment: "Bookmarks view title")) · \(audiobook.bookmarks.count)",
            identifier: AccessibilityIdentifiers.Player.bookmarksTab
        ))
        // On a phone it takes the cover's place.
        if isPanel {
            items.append(.init(
                id: .text, name: NSLocalizedString("Text", comment: "Beside the player: what is being said, to read along"),
                identifier: AccessibilityIdentifiers.Player.textTab
            ))
        }
        return GlidingTabs(items: items, shown: shownPage, pillFill: .primary.opacity(0.12)) { page = $0 }
    }

    /// "14 of 42 · 12h 14m left". Not from the player's clock, which ticks too often.
    private var subtitle: String {
        if page == .bookmarks {
            return NSLocalizedString("Tap a bookmark to go back to it.", comment: "Bookmarks sheet: subtitle")
        }
        let left = String(
            format: NSLocalizedString("%@ left", comment: "Remaining listening time"), audiobook.timeLeft.hoursMinutesFormatted
        )
        let chapters = audiobook.sortedChapters
        guard let index = chapters.currentIndex(at: audiobook.latestPosition) else { return left }
        return String(
            format: NSLocalizedString("%d of %d", comment: "Position in a count: chapter 51 of 75, book 1 of 3"),
            index + 1, chapters.count
        ) + " · " + left
    }

    // MARK: Bookmarks

    @ViewBuilder
    private var bookmarkList: some View {
        if bookmarks.isEmpty {
            ContentUnavailableView(
                NSLocalizedString("No bookmarks yet", comment: "No bookmarks empty state title"),
                systemImage: "bookmark"
            )
            .frame(maxHeight: .infinity)
        } else {
            List(bookmarks, id: \.id) { bookmark in
                BookmarkRowView(
                    bookmark: bookmark,
                    onTap: { go(to: bookmark.timestamp) },
                    onDelete: { audiobookManager.deleteBookmark(bookmark) }
                )
                .listSheetRow()
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    private var bookmarkFooter: some View {
        HStack {
            Button {
                withHapticFeedback {
                    newTime = bookmarkTime
                    showingAdd = true
                }
            } label: {
                Label(NSLocalizedString("Add Bookmark", comment: "Add bookmark button title"), systemImage: "plus")
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.addBookmarkButton)
            Spacer()
            if !bookmarks.isEmpty {
                ShareLink(item: BookmarkExport.text(for: audiobook)) {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(NSLocalizedString("Share All Bookmarks", comment: "Bookmarks: share the whole list as text"))
            }
        }
        .buttonStyle(.plain)
        .scaledFont(15, weight: .semibold)
        .accentText()
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { SheetHairline() }
    }
}

#Preview("Empty") {
    BookContentsView(audiobook: PreviewContent.audiobookLong(), opensOn: .bookmarks)
}


#Preview("With bookmarks") {
    BookContentsView(audiobook: PreviewContent.audiobookFinished(), opensOn: .bookmarks)
}
