import LibraryModels
import SwiftUI

/// An audiobook's bookmarks, and beside them where the listener has been in it.
struct BookmarksView: View {
    private enum Page { case bookmarks, history }

    let audiobook: AudiobookModel
    let globalAudioManager: GlobalAudioManager
    private let audiobookManager = AudiobookManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var page = Page.bookmarks
    @State private var showingAdd = false
    @State private var newTitle = ""
    @State private var newNote = ""
    /// Where the listener was when they tapped +, not where they finish typing.
    @State private var newTime: TimeInterval = 0
    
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
        dismiss()
    }

    var body: some View {
        NavigationStack {
            Group {
                if page == .history {
                    ListeningHistoryView(audiobook: audiobook, onSeek: go)
                } else if bookmarks.isEmpty {
                    VStack(spacing: 20) {
                        Image(systemName: "bookmark")
                            .font(.system(size: 60))
                            .foregroundStyle(.secondary)
                        
                        Text(NSLocalizedString("No bookmarks yet", comment: "No bookmarks empty state title"))
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text(NSLocalizedString("Tap + to bookmark the current position", comment: "No bookmarks instructions"))
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                } else {
                    List {
                        ForEach(bookmarks, id: \.id) { bookmark in
                            BookmarkRowView(
                                bookmark: bookmark,
                                onTap: {
                                    go(to: bookmark.timestamp)
                                },
                                onDelete: {
                                    audiobookManager.deleteBookmark(bookmark)
                                }
                            )
                        }
                    }
                }
            }
            .navigationTitle(NSLocalizedString("Bookmarks", comment: "Bookmarks view title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker(NSLocalizedString("Bookmarks", comment: "Bookmarks view title"), selection: $page) {
                        Text(NSLocalizedString("Bookmarks", comment: "Bookmarks view title")).tag(Page.bookmarks)
                        Text(NSLocalizedString("History", comment: "Beside Bookmarks: where the listener has been")).tag(Page.history)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                if page == .bookmarks {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            withHapticFeedback {
                                newTime = bookmarkTime
                                showingAdd = true
                            }
                        } label: {
                            Label(NSLocalizedString("Add Bookmark", comment: "Add bookmark button title"), systemImage: "plus")
                        }
                        .accessibilityIdentifier(AccessibilityIdentifiers.Player.addBookmarkButton)
                    }
                }
                if page == .bookmarks, !bookmarks.isEmpty {
                    ToolbarItem(placement: .secondaryAction) {
                        ShareLink(item: BookmarkExport.text(for: audiobook)) {
                            Label(
                                NSLocalizedString("Share All Bookmarks", comment: "Bookmarks: share the whole list as text"),
                                systemImage: "square.and.arrow.up"
                            )
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Done", comment: "Done button")) { withHapticFeedback { dismiss() } }
                }
            }
            .sheet(isPresented: $showingAdd) {
                BookmarkFormView(
                    heading: NSLocalizedString("Add Bookmark", comment: "Add bookmark view title"),
                    title: $newTitle, note: $newNote, onSave: addBookmark
                )
            }
        }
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
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(bookmark.displayTitle)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    
                    Spacer()
                    
                    Text(bookmark.timestamp.clockFormatted)
                        .font(.caption)
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.1))
                        .clipShape(.rect(cornerRadius: 4))
                }
                
                if let note = bookmark.note, !note.isEmpty {
                    Text(note)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                
                Text(formatDate(bookmark.dateCreated))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(NSLocalizedString("Delete", comment: "Delete bookmark button")) {
                withHapticFeedback { showingDeleteAlert = true }
            }
            .tint(.red)
            Button(NSLocalizedString("Edit", comment: "Edit bookmark button")) { withHapticFeedback { edit() } }
                .tint(.accentColor)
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
    }
}

#Preview("Empty") {
    BookmarksView(audiobook: PreviewContent.audiobookLong(), globalAudioManager: GlobalAudioManager.shared)
}


#Preview("With bookmarks") {
    BookmarksView(audiobook: PreviewContent.audiobookFinished(), globalAudioManager: GlobalAudioManager.shared)
}

#Preview("Bookmarks") {
    NavigationStack {
        BookmarksView(
            audiobook: PreviewContent.audiobookFinished(),
            globalAudioManager: GlobalAudioManager.shared
        )
    }
}

