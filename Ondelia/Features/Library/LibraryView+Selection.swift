import LibraryModels
import SwiftUI

// MARK: - Multi-selection and bulk actions
extension LibraryView {
    var selectedBooks: [AudiobookModel] {
        audiobookManager.audiobooks.filter { selectedIDs.contains($0.id) }
    }

    func endSelecting() {
        selecting = false
        selectedIDs.removeAll()
    }

    /// Selecting: the tap toggles the book. Otherwise it opens the detail screen.
    func tapBook(_ audiobook: AudiobookModel) {
        guard selecting else {
            openPage(of: audiobook)
            return
        }
        if selectedIDs.remove(audiobook.id) == nil {
            selectedIDs.insert(audiobook.id)
        }
    }

    /// The check badge over a grid cell while selecting. The list row draws `SelectionMark`
    /// itself, in place of its chevron.
    @ViewBuilder
    func selectionBadge(for audiobook: AudiobookModel) -> some View {
        if selecting {
            SelectionMark(isSelected: selectedIDs.contains(audiobook.id))
                .padding(8)
        }
    }

    // ponytail: each mark/delete call refetches the library. Fine for tens of books; batch the
    // save in ListenerState if someone selects hundreds.
    func markSelected(finished: Bool) {
        ReadMarks.shared.mark(selectedBooks, finished: finished)
        endSelecting()
    }

    func deleteSelected(_ books: [AudiobookModel]) {
        for book in books {
            audiobookManager.deleteAudiobook(book)
        }
        if let shown = audiobookForDetail, books.contains(where: { $0.id == shown.id }) {
            audiobookForDetail = nil
        }
        if let shown = bookFromCollection, books.contains(where: { $0.id == shown.id }) {
            bookFromCollection = nil
        }
        endSelecting()
    }

    /// What is done most to the audiobooks picked. The count, at the top, opens the rest.
    var selectionBar: some View {
        let books = selectedBooks
        let marksRead = books.isEmpty || books.contains { !$0.isFinished }
        return SelectionBar(
            marksRead: marksRead,
            collect: { collectSelected() },
            mark: { markSelected(finished: marksRead) },
            delete: { activeAlert = .confirmDeleteMany(books) }
        )
        .disabled(books.isEmpty)
    }

    private func collectSelected() {
        let books = selectedBooks
        endSelecting()
        openCollectionPicker(for: books)
    }

    @ToolbarContentBuilder
    func libraryToolbar(_ shelfBooks: [AudiobookModel]) -> some ToolbarContent {
        if selecting {
            ToolbarItem(placement: .topBarLeading) {
                Button(NSLocalizedString("Cancel", comment: "Cancel button")) {
                    withHapticFeedback { endSelecting() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    bulkMenuItems(shelfBooks)
                } label: {
                    Text(String(
                        format: NSLocalizedString("%d selected", comment: "Selection count in the library toolbar"),
                        selectedIDs.count
                    ))
                    .scaledFont(15, weight: .semibold)
                }
            }
        } else {
            // Selecting acts on library books; the server shelf has none to act on.
            if !showsServer {
                ToolbarItem(placement: .topBarLeading) {
                    Button(NSLocalizedString("Select", comment: "Enter library selection mode")) {
                        withHapticFeedback { selecting = true }
                    }
                    .disabled(shelfBooks.isEmpty)
                }
            }
            if catalog.isMissingServer || !catalog.accountsToSignIn.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { serverUnreachableButton }
            }
            if hardcoverNeedsSignIn {
                ToolbarItem(placement: .topBarTrailing) { hardcoverSignInButton }
            }
            if showsLibrarianButton {
                // Its own light rather than the bar's glass.
                ToolbarItem(placement: .topBarTrailing) { librarianButton }.sharedBackgroundVisibility(.hidden)
            }
            importToolbarItem
        }
    }

    @ViewBuilder
    func bulkMenuItems(_ shelfBooks: [AudiobookModel]) -> some View {
        Button {
            selectedIDs = Set(shelfBooks.map(\.id))
        } label: {
            Label(NSLocalizedString("Select All", comment: "Select every book on the shelf"), systemImage: "checklist")
        }
        .disabled(selectedIDs.count == shelfBooks.count)

        Button { collectSelected() } label: {
            Label(NSLocalizedString("Add to Collection", comment: "Collection picker title"), systemImage: "folder.badge.plus")
        }
        .disabled(selectedIDs.isEmpty)

        Button {
            withHapticFeedback { markSelected(finished: true) }
        } label: {
            Label(NSLocalizedString("Mark as Read", comment: "Mark as read"), systemImage: "checkmark.circle")
        }
        .disabled(selectedIDs.isEmpty)

        Button {
            withHapticFeedback { markSelected(finished: false) }
        } label: {
            Label(NSLocalizedString("Mark as Unread", comment: "Mark as unread"), systemImage: "circle")
        }
        .disabled(selectedIDs.isEmpty)

        Divider()

        Button(role: .destructive) {
            activeAlert = .confirmDeleteMany(selectedBooks)
        } label: {
            Label(NSLocalizedString("Delete", comment: "Delete button"), systemImage: "trash")
        }
        .tint(.red)
        .disabled(selectedIDs.isEmpty)
    }
}

/// Under the shelf while audiobooks are being picked, as the system's own bars are: its words keep to a size that
/// fits, and a long press shows them larger.
private struct SelectionBar: View {
    let marksRead: Bool
    let collect: () -> Void
    let mark: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(
                NSLocalizedString("Add to Collection", comment: "Collection picker title"),
                symbol: "folder.badge.plus", action: collect
            )
            item(
                marksRead
                    ? NSLocalizedString("Mark as Read", comment: "Mark as read")
                    : NSLocalizedString("Mark as Unread", comment: "Mark as unread"),
                symbol: marksRead ? "checkmark.circle" : "circle", action: mark
            )
            item(NSLocalizedString("Delete", comment: "Delete button"), symbol: "trash", action: delete)
                .foregroundStyle(Color.deleteRed)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 10)
        .glassEffect(.regular, in: .rect(cornerRadius: 30, style: .continuous))
        .frame(maxWidth: 460)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func item(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { withHapticFeedback { action() } } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium)).frame(height: 24)
                Text(title).scaledFont(11, weight: .medium).lineLimit(2).multilineTextAlignment(.center)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer { Label(title, systemImage: symbol) }
    }
}

/// The circle that becomes a check when a book is picked.
struct SelectionMark: View {
    let isSelected: Bool

    var body: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 22))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, isSelected ? Color.chosenAccent : Color.black.opacity(0.35))
            .accessibilityHidden(true)
    }
}
