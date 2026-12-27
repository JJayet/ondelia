import LibraryModels
import SwiftUI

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
