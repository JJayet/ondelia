import SwiftUI

/// The earlier conversations, to read again or carry on, and a fresh start.
struct LibrarianHistorySheet: View {
    static var title: String {
        NSLocalizedString("Previous Conversations", comment: "The Librarian: what was said with it before")
    }
    @Environment(\.dismiss) private var dismiss
    private let conversation = LibrarianConversation.shared
    private let history = LibrarianHistory.shared

    /// The one on screen is not a previous one.
    private var previous: [LibrarianHistory.Conversation] { history.conversations.filter { $0.id != conversation.id } }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(closeIdentifier: "librarian_history_close") {
                Text(Self.title).scaledFont(22, weight: .bold).accessibilityAddTraits(.isHeader)
            }
            List {
                Group {
                    Text(previous.isEmpty
                        ? NSLocalizedString("Nothing for now.", comment: "The Librarian: no taste of the listener was noted")
                        : NSLocalizedString(
                            "They stay on this device. Swipe one to delete it.",
                            comment: "The Librarian: over the previous conversations"
                        ))
                        .scaledFont(15)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                    if !conversation.turns.isEmpty { startOver }
                    ForEach(previous) { row($0) }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
            }
            .listStyle(.plain)
        }
        .listSheet()
    }

    private var startOver: some View {
        Button(NSLocalizedString("New Conversation", comment: "The Librarian: begin again from the opening question")) {
            withHapticFeedback { conversation.startOver() }
            dismiss()
        }
        .buttonStyle(.capsule(.quiet, height: 52))
        .padding(.vertical, 14)
        .listRowSeparator(.hidden)
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.startOverButton)
    }

    private func row(_ kept: LibrarianHistory.Conversation) -> some View {
        Button {
            withHapticFeedback { conversation.open(kept) }
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(kept.turns.first?.message ?? "").scaledFont(16, weight: .semibold).lineLimit(2)
                Text(details(of: kept)).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.historyRow)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                withHapticFeedback { history.delete(kept.id) }
            } label: {
                Label(NSLocalizedString("Delete", comment: "Delete button"), systemImage: "trash")
            }
        }
    }

    /// "December 12 · Emma": when, and the last book it offered.
    private func details(of kept: LibrarianHistory.Conversation) -> String {
        [kept.date.formatted(.dateTime.day().month(.wide)), kept.turns.last { $0.offer != nil }?.offer?.title]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
