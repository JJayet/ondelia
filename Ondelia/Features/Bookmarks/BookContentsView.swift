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
    enum Page { case chapters, bookmarks }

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
    private var shownPage: Page { isPanel && audiobook.chapters.isEmpty ? .bookmarks : page }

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
        HStack(spacing: 4) {
            if !audiobook.chapters.isEmpty {
                tab(NSLocalizedString("Chapters", comment: "Chapter list sheet title"), .chapters)
            }
            tab(
                "\(NSLocalizedString("Bookmarks", comment: "Bookmarks view title")) · \(audiobook.bookmarks.count)",
                .bookmarks
            )
        }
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

    private func tab(_ title: String, _ target: Page) -> some View {
        Button {
            withHapticFeedback { page = target }
        } label: {
            Text(title)
                .scaledFont(15.5, weight: .semibold)
                .foregroundStyle(shownPage == target ? .primary : .secondary)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(.primary.opacity(shownPage == target ? 0.12 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(shownPage == target ? .isSelected : [])
        .accessibilityIdentifier(target == .bookmarks
            ? AccessibilityIdentifiers.Player.bookmarksTab
            : AccessibilityIdentifiers.Player.chaptersTab)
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

struct BookmarkRowView: View {
    let bookmark: BookmarkModel
    let onTap: () -> Void
    let onDelete: () -> Void
    @State private var showingDeleteAlert = false
    @State private var isEditing = false
    @State private var title = ""
    @State private var note = ""

    private func edit() {
        title = bookmark.title ?? ""
        note = bookmark.note ?? ""
        isEditing = true
    }

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 10) {
                        Text(bookmark.displayTitle)
                            .scaledFont(15.5, weight: .semibold)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(bookmark.timestamp.clockFormatted)
                            .scaledFont(13, weight: .medium)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Text(bookmark.note.flatMap { $0.isEmpty ? nil : $0 } ?? formatDate(bookmark.dateCreated))
                        .scaledFont(13.5)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(NSLocalizedString("Delete", comment: "Delete bookmark button")) {
                withHapticFeedback { showingDeleteAlert = true }
            }
            .tint(.red)
            Button(NSLocalizedString("Edit", comment: "Edit bookmark button")) { withHapticFeedback { edit() } }
                .tint(.chosenAccent)
        }
        .contextMenu {
            Button(NSLocalizedString("Edit", comment: "Edit bookmark button"), systemImage: "pencil") {
                withHapticFeedback { edit() }
            }
            ShareLink(item: BookmarkExport.text(for: bookmark))
            Button(NSLocalizedString("Delete", comment: "Delete bookmark button"), systemImage: "trash", role: .destructive) {
                withHapticFeedback { showingDeleteAlert = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            BookmarkFormView(
                heading: NSLocalizedString("Edit Bookmark", comment: "Edit bookmark view title"),
                title: $title, note: $note
            ) {
                AudiobookManager.shared.updateBookmark(bookmark, title: title, note: note)
            }
        }
        .alert(NSLocalizedString("Delete Bookmark", comment: "Delete bookmark alert title"), isPresented: $showingDeleteAlert) {
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) { withHapticFeedback {} }
            Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                withHapticFeedback { onDelete() }
            }
        } message: {
            Text(NSLocalizedString("Are you sure you want to delete this bookmark?", comment: "Delete bookmark confirmation message"))
        }
    }
    
    
    private func formatDate(_ date: Date?) -> String {
        guard let date = date else { return "" }
        
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

/// The title and note of a bookmark, new or not.
struct BookmarkFormView: View {
    let heading: String
    @Binding var title: String
    @Binding var note: String
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            Form {
                Section(NSLocalizedString("Bookmark Details", comment: "Bookmark details form section header")) {
                    TextField(NSLocalizedString("Bookmark Title", comment: "Bookmark title text field placeholder"), text: $title)
                    TextField(NSLocalizedString("Note (Optional)", comment: "Bookmark note text field placeholder"), text: $note, axis: .vertical)
                        .lineLimit(3...6)
                }
                .cardRows()
            }
            .navigationTitle(heading)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Cancel", comment: "Cancel button")) { withHapticFeedback { dismiss() } }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Save", comment: "Save button")) { withHapticFeedback { onSave(); dismiss() } }
                    .fontWeight(.semibold)
                }
            }
        }
        .tintedSheet()
    }
}

#Preview("Empty") {
    BookContentsView(audiobook: PreviewContent.audiobookLong(), opensOn: .bookmarks)
}


#Preview("With bookmarks") {
    BookContentsView(audiobook: PreviewContent.audiobookFinished(), opensOn: .bookmarks)
}
