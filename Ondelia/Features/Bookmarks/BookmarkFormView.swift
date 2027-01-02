import LibraryModels
import SwiftUI

/// A bookmark being written: a new one at a place of the audiobook, or one that is there already.
enum BookmarkDraft: Identifiable {
    case new(at: TimeInterval)
    case edit(BookmarkModel)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let bookmark): bookmark.id.uuidString
        }
    }

    var heading: String {
        switch self {
        case .new: NSLocalizedString("Add Bookmark", comment: "Add bookmark view title")
        case .edit: NSLocalizedString("Edit Bookmark", comment: "Edit bookmark view title")
        }
    }
}

/// The title and note of a bookmark, new or not.
struct BookmarkFormView: View {
    private let heading: String
    private let onSave: (_ title: String, _ note: String) -> Void
    private let onClose: () -> Void
    @State private var title: String
    @State private var note: String

    init(
        draft: BookmarkDraft, onSave: @escaping (_ title: String, _ note: String) -> Void, onClose: @escaping () -> Void
    ) {
        heading = draft.heading
        self.onSave = onSave
        self.onClose = onClose
        var written: BookmarkModel?
        if case .edit(let bookmark) = draft { written = bookmark }
        _title = State(initialValue: written?.title ?? "")
        _note = State(initialValue: written?.note ?? "")
    }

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
            .scrollContentBackground(.hidden)
            .background(Color.sheet)
            .navigationTitle(heading)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Cancel", comment: "Cancel button")) { withHapticFeedback { onClose() } }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Save", comment: "Save button")) {
                        withHapticFeedback {
                            onSave(title, note)
                            onClose()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .accessibilityAction(.escape) { onClose() }
    }
}
