import SwiftUI

/// What the Librarian keeps about the listener, line by line, each to be forgotten; and a fresh start.
struct LibrarianMemory: View {
    var showsTitle = false
    /// After the conversation was cleared.
    var onStartOver: () -> Void = {}
    private let tastes = LibrarianTastes.shared
    private let conversation = LibrarianConversation.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsTitle {
                Text(LibrarianMemorySheet.title)
                    .scaledFont(14, weight: .semibold)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 4)
            }
            ForEach(tastes.notes.reversed(), id: \.self) { note in
                HStack(spacing: 10) {
                    Text(note)
                        .scaledFont(showsTitle ? 14.5 : 16, weight: .medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                    ForgetButton(note: note)
                }
                .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.14)).frame(height: 0.5) }
            }
            if tastes.notes.isEmpty {
                Text(NSLocalizedString("Nothing for now.", comment: "The Librarian: no taste of the listener was noted"))
                    .scaledFont(showsTitle ? 14.5 : 16)
                    .foregroundStyle(showsTitle ? .secondary : .primary)
                    .padding(.vertical, showsTitle ? 4 : 16)
            }
            if !conversation.turns.isEmpty {
                Button(NSLocalizedString("New Conversation", comment: "The Librarian: clear what was said")) {
                    withHapticFeedback {
                        conversation.startOver()
                        onStartOver()
                    }
                }
                .buttonStyle(.capsule(.quiet, height: showsTitle ? 44 : 52))
                .padding(.top, 18)
                .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.startOverButton)
            }
        }
    }
}

/// The same behind a button, on a phone.
struct LibrarianMemorySheet: View {
    static var title: String { NSLocalizedString("What I Remember About You", comment: "The Librarian: the tastes it noted") }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(closeIdentifier: "librarian_tastes_close") {
                Text(Self.title).scaledFont(22, weight: .bold).accessibilityAddTraits(.isHeader)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(NSLocalizedString(
                        "Only your tastes, never your moods. All of it stays on this device.",
                        comment: "The Librarian: over the tastes it noted"
                    ))
                    .scaledFont(15)
                    .foregroundStyle(.secondary)
                    LibrarianMemory { dismiss() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
        .tintedSheet()
        .presentationDetents([.medium, .large])
    }
}

struct ForgetButton: View {
    let note: String

    var body: some View {
        Button(NSLocalizedString("Forget", comment: "The Librarian: drop a taste it noted")) {
            withHapticFeedback { LibrarianTastes.shared.forget(note) }
        }
        .buttonStyle(.plain)
        .scaledFont(14.5, weight: .semibold)
        .accentText()
        .frame(minHeight: 44)
        .accessibilityLabel(String(format: NSLocalizedString("Forget: %@", comment: "The Librarian: drop a taste it noted, read aloud"), note))
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.forgetButton)
    }
}
