import SwiftUI

/// What the Librarian keeps about the listener, line by line, each to be forgotten; and a fresh start.
struct LibrarianMemory: View {
    var showsTitle = false
    /// After the conversation was cleared.
    var onStartOver: () -> Void = {}
    private let tastes = LibrarianTastes.shared
    private let conversation = LibrarianConversation.shared

    static var whoAnswers: String { NSLocalizedString("Who Answers", comment: "The Librarian: this device, or the listener's ChatGPT") }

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
            ChatGPTPicker(title: Self.whoAnswers, use: .librarian)
                .background(.primary.opacity(0.07), in: .rect(cornerRadius: 20, style: .continuous))
                .padding(.top, 14)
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
                    Text(LibrarianConversation.hasChatGPT
                        ? NSLocalizedString(
                            "Meant for your tastes in books only. If anything else slips in, tap Forget. It is kept on this device, and goes to ChatGPT with your messages.",
                            comment: "The Librarian: over the tastes it noted, when ChatGPT answers"
                        )
                        : NSLocalizedString(
                            "Meant for your tastes in books only. If anything else slips in, tap Forget. All of it stays on this device.",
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

/// The Librarian in Settings: whether it is there at all, who answers, what it remembers, and what leaves the device
/// for it.
struct LibrarianSettingsSection: View {
    @AppStorage(LibrarianConversation.isOnKey) private var isOn = true
    @State private var showsMemory = false
    private let tastes = LibrarianTastes.shared

    var body: some View {
        SettingsSection(title: NSLocalizedString("The Librarian", comment: "Who recommends books, in a conversation")) {
            SettingsToggle(
                title: NSLocalizedString("Show the Librarian", comment: "Settings: switch the Librarian on or off"),
                subtitle: NSLocalizedString("It helps you find your next audiobook.", comment: "Settings: what the Librarian is for"),
                isOn: $isOn
            )
            .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.settingsToggle)
            if isOn {
                SettingsDivider()
                ChatGPTPicker(title: LibrarianMemory.whoAnswers, use: .librarian)
                SettingsDivider()
                memoryRow
            }
            Text(explanation)
                .scaledFont(12)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
        }
        .sheet(isPresented: $showsMemory) { LibrarianMemorySheet() }
        // Nobody will read the answer it was working on.
        .onChange(of: isOn) { _, isOn in if !isOn { LibrarianConversation.shared.stop() } }
    }

    private var memoryRow: some View {
        Button {
            withHapticFeedback { showsMemory = true }
        } label: {
            SettingsRow(title: NSLocalizedString("What It Remembers About You", comment: "Settings: the tastes the Librarian noted")) {
                SettingsValue(text: String(
                    format: NSLocalizedString("%d tastes", comment: "Settings: how many tastes the Librarian noted"), tastes.notes.count
                ))
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.settingsMemoryRow)
    }

    private var explanation: String {
        guard isOn else {
            let kept = NSLocalizedString("What it remembers about you stays on this device.", comment: "Settings: the Librarian is switched off")
            // The same yes covers both, and switching one off leaves the other.
            guard LibrarianConversation.hasChatGPT, BookTidbits.shared.isOn == true else { return kept }
            return kept + " " + NSLocalizedString(
                "About the Book still asks your ChatGPT. It has its own switch.",
                comment: "Settings: the Librarian is switched off, and the tidbits are not"
            )
        }
        if LibrarianConversation.hasChatGPT {
            return NSLocalizedString(
                "Your messages, your titles and how far you are go to OpenAI. Your audio files and your bookmarks stay here.",
                comment: "Settings: what the Librarian sends when ChatGPT answers"
            )
        }
        return LibrarianConversation.silence?.message ?? NSLocalizedString(
            "It all happens on this device: it only knows your own books.",
            comment: "Settings: the Librarian when this device answers"
        )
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
