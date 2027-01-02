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
    /// The bookmark being written. A new one is where the listener was when they tapped +, not where they finish typing.
    @State private var draft: BookmarkDraft?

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

    private func save(_ draft: BookmarkDraft, title: String, note: String) {
        switch draft {
        case .new(let time):
            audiobookManager.createBookmark(
                for: audiobook,
                at: time,
                title: title.isEmpty ? BookmarkModel.defaultTitle(at: time) : title,
                note: note.isEmpty ? nil : note
            )
        case .edit(let bookmark):
            audiobookManager.updateBookmark(bookmark, title: title, note: note)
        }
    }

    /// The place belongs to this book, which is not necessarily the one playing: seeking alone
    /// would move that one.
    private func go(to time: TimeInterval) {
        globalAudioManager.loadAudiobook(audiobook)
        globalAudioManager.seek(to: time)
        if !isPanel { dismiss() }
    }

    /// From the page of an audiobook that is not in the player, a bookmark is asked for to be heard. In the player,
    /// what is paused stays so.
    private func open(_ bookmark: BookmarkModel) {
        let isInPlayer = globalAudioManager.currentAudiobook?.id == audiobook.id
        go(to: bookmark.timestamp)
        if !isInPlayer { globalAudioManager.startPlaybackAfterOpeningBook() }
    }

    var body: some View {
        if isPanel {
            contents
                .scrollContentBackground(.hidden)
                .background(Color.calmFill)
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
                .sheet(item: $draft) { form($0).tintedSheet() }
        } else {
            contents
                .accessibilityHidden(draft != nil)
                // In this sheet rather than in another over it.
                .overlay { if let draft { form(draft).id(draft.id).transition(.opacity) } }
                .animation(.easeInOut(duration: 0.2), value: draft?.id)
                .onChange(of: draft?.id) { AccessibilityNotification.ScreenChanged().post() }
                .interactiveDismissDisabled(draft != nil)
                .listSheet()
        }
    }

    private func form(_ draft: BookmarkDraft) -> some View {
        BookmarkFormView(draft: draft) { title, note in
            save(draft, title: title, note: note)
        } onClose: {
            self.draft = nil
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
            SheetHeader(closeIdentifier: AccessibilityIdentifiers.Player.contentsCloseButton) {
                tabs.padding(.leading, -8)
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
                    onTap: { open(bookmark) },
                    onEdit: { draft = .edit(bookmark) },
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
                withHapticFeedback { draft = .new(at: bookmarkTime) }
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
