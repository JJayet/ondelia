import LibraryModels
import SwiftUI

extension BookActions {
    /// The Library's own actions, for a screen that hosts them with `bookPage(_:sheet:deleting:)`.
    init(sheet: Binding<BookActionSheet?>, deleting: Binding<AudiobookModel?>) {
        self.init(
            edit: { sheet.wrappedValue = .edit($0) },
            linkHardcover: { sheet.wrappedValue = .hardcover($0) },
            addToCollection: { sheet.wrappedValue = .collection($0) },
            linkServer: { sheet.wrappedValue = .server($0) },
            delete: { deleting.wrappedValue = $0 }
        )
    }
}

extension View {
    /// Pushes `book`'s page, and hosts what its actions need: their sheets, and the question before
    /// deleting it.
    func bookPage(
        _ book: Binding<AudiobookModel?>, sheet: Binding<BookActionSheet?>, deleting: Binding<AudiobookModel?>
    ) -> some View {
        modifier(BookPageHost(book: book, sheet: sheet, deleting: deleting))
    }
}

private struct BookPageHost: ViewModifier {
    @Binding var book: AudiobookModel?
    @Binding var sheet: BookActionSheet?
    @Binding var deleting: AudiobookModel?

    func body(content: Content) -> some View {
        content
            .fliesPages()
            .navigationDestination(item: $book) {
                BookDetailView(audiobook: $0, actions: BookActions(sheet: $sheet, deleting: $deleting))
            }
            .sheet(item: $sheet) { $0.content }
            .alert(
                NSLocalizedString("Delete Audiobook", comment: "Delete confirmation alert title"),
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { audiobook in
                Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
                Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                    // Not left on the page of a book that no longer exists.
                    if book?.id == audiobook.id { book = nil }
                    AudiobookManager.shared.deleteAudiobook(audiobook)
                }
            } message: { audiobook in
                Text(String(
                    format: NSLocalizedString(
                        "'%@', its progress and its bookmarks will be removed. This cannot be undone.",
                        comment: "Delete confirmation alert message"
                    ),
                    audiobook.title ?? AudiobookModel.unknownTitle
                ))
            }
    }
}
