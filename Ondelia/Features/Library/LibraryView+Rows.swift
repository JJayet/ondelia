import LibraryModels
import SwiftUI

// MARK: - Row Builders
extension LibraryView {
    /// The bands of a table reach a little past the margin, so its titles line up with the rest.
    func rowInsets(inTable: Bool) -> EdgeInsets {
        let vertical: CGFloat = inTable ? 0 : 8
        let side = inTable ? shelfMargin - 10 : shelfMargin
        return EdgeInsets(top: vertical, leading: side, bottom: vertical, trailing: side)
    }

    /// `line`: its place in the table; nil for a card of the list.
    func libraryRow(audiobook: AudiobookModel, line: Int?) -> some View {
        Group {
            if let line {
                tableLine(audiobook, line: line)
            } else {
                EnhancedAudiobookRowView(
                    audiobook: audiobook,
                    selection: selecting ? selectedIDs.contains(audiobook.id) : nil
                ) { tapBook(audiobook) }
            }
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.audiobookCell)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(rowInsets(inTable: line != nil))
        // No full swipe: the gesture would delete the book, its progress and its
        // bookmarks with nothing to confirm and nothing to undo.
        // No swipes on the Mac at all: a trackpad swipe left the row pushed aside under
        // two tall blocks, and the right-click menu already holds every action.
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !Platform.isMac {
                Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                    withHapticFeedback { activeAlert = .confirmDelete(audiobook) }
                }
                // The app-wide accent tint wins over the destructive role's red without this.
                .tint(.red)
            }
        }
        // Nor here: a swipe too long marked an audiobook as read.
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if !Platform.isMac {
            Button(audiobook.isFinished ? NSLocalizedString("Mark Unread", comment: "Mark as unread") : NSLocalizedString("Mark Read", comment: "Mark as read")) {
                withHapticFeedback {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        ReadMarks.shared.toggle(audiobook)
                    }
                }
            }
            .tint(audiobook.isFinished ? .orange : .green)

            Button(NSLocalizedString("Edit", comment: "Edit bookmark button")) {
                withHapticFeedback { audiobookToEdit = audiobook }
            }
            .tint(.chosenAccent)
            }
        }
        .contextMenu {
            BookActionsMenu(audiobook: audiobook, actions: bookActions)
        }
    }

    private func tableLine(_ audiobook: AudiobookModel, line: Int) -> some View {
        let isSelected = selecting && selectedIDs.contains(audiobook.id)
        return Button {
            withHapticFeedback { tapBook(audiobook) }
        } label: {
            LibraryTableLine(
                title: audiobook.title ?? AudiobookModel.unknownTitle,
                author: audiobook.author ?? "",
                progress: audiobook.latestProgress,
                isFinished: audiobook.isFinished,
                duration: audiobook.duration,
                isBanded: line.isMultiple(of: 2)
            ) {
                CoverArtView(audiobook: audiobook, size: 36, cornerRadius: 6, shadowOpacity: 0)
                    .accessibilityHidden(true)
                    .coverPlace(.shelf, of: .book(audiobook), cornerRadius: 6, pops: 1.08)
                    .overlay { if selecting { SelectionMark(isSelected: isSelected) } }
            } marks: {
                if !audiobookManager.isOnDevice(audiobook) {
                    Image(systemName: "icloud.and.arrow.down")
                        .scaledSymbol(11, weight: .semibold)
                        .foregroundStyle(Color.quietText)
                        .accessibilityLabel(NSLocalizedString("Not on this device", comment: "Missing audio badge"))
                }
                if audiobook.hardcover != nil { HardcoverLinkMark() }
                CreditsScanMark(audiobook: audiobook)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
