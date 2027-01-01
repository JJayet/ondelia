import LibraryModels
import SwiftUI

struct BookmarkRowView: View {
    let bookmark: BookmarkModel
    let onTap: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var showingDeleteAlert = false

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Image(systemName: "bookmark.fill")
                    .scaledSymbol(14)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    RowOrColumn(spacing: 10, columnSpacing: 2) {
                        Text(bookmark.displayTitle)
                            .scaledFont(15.5, weight: .semibold)
                            .wrapsWhenLarge()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(bookmark.timestamp.clockFormatted)
                            .scaledFont(13, weight: .medium)
                            .monospacedDigit()
                            .foregroundStyle(Color.quietText)
                    }
                    Text(bookmark.note.flatMap { $0.isEmpty ? nil : $0 } ?? formatDate(bookmark.dateCreated))
                        .scaledFont(13.5)
                        .foregroundStyle(Color.quietText)
                }
                .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(NSLocalizedString("Delete", comment: "Delete bookmark button")) {
                withHapticFeedback { showingDeleteAlert = true }
            }
            .tint(.red)
            Button(NSLocalizedString("Edit", comment: "Edit bookmark button")) { withHapticFeedback { onEdit() } }
                .tint(.chosenAccent)
        }
        .contextMenu {
            Button(NSLocalizedString("Edit", comment: "Edit bookmark button"), systemImage: "pencil") {
                withHapticFeedback { onEdit() }
            }
            ShareLink(item: BookmarkExport.text(for: bookmark))
            Button(NSLocalizedString("Delete", comment: "Delete bookmark button"), systemImage: "trash", role: .destructive) {
                withHapticFeedback { showingDeleteAlert = true }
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
