import SwiftUI

/// Who does it: this device, or the listener's ChatGPT, which asks before anything leaves.
struct ChatGPTPicker: View {
    let title: String
    let use: ChatGPTAccount.Use
    /// In Settings only.
    var showsPlan = true
    @State private var isAsking = false
    private let account = ChatGPTAccount.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsPicker(
                title: title,
                selection: Binding(get: { account.answers(for: use) }, set: { isOn in
                    if isOn { isAsking = !account.answers(for: use) } else { account.setAnswers(false, for: use) }
                }),
                choices: [false, true]
            ) { isChatGPT in
                isChatGPT
                    ? NSLocalizedString("Your ChatGPT", comment: "Who answers: the listener's own ChatGPT")
                    : NSLocalizedString("This Device", comment: "Who answers: Apple's model, on the device")
            }
            if showsPlan, account.answers(for: use) { ChatGPTPlanLine() }
        }
        .sheet(isPresented: $isAsking) { ChatGPTConsentSheet(use: use) }
    }
}

/// Whose plan is used, and where to see what is left of it: OpenAI asks for both, by the field or by what chooses who
/// answers. By the field, it took the room of the conversation.
private struct ChatGPTPlanLine: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                title.lineLimit(1)
                Text(verbatim: "·").foregroundStyle(Color.quietText).accessibilityHidden(true)
                link.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                link
            }
        }
        .scaledFont(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        // Tall enough to tap, and close to the row over it all the same.
        .padding(.top, dynamicTypeSize.isAccessibilitySize ? 0 : -18)
    }

    private var title: some View {
        Text(NSLocalizedString("Using your ChatGPT plan", comment: "Settings: under who answers, when it is ChatGPT"))
            .foregroundStyle(Color.quietText)
    }

    @ViewBuilder
    private var link: some View {
        if let usage = ChatGPTAccount.usageURL {
            Link(destination: usage) {
                Text(ChatGPTAccountRow.usageTitle)
                    .fontWeight(.semibold)
                    .accentText()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.ChatGPT.usageLink)
        }
    }
}

/// The listener's ChatGPT among the other accounts: the way in, what it has left, and the way out.
struct ChatGPTAccountRow: View {
    @State private var isAsking = false
    @State private var isConfirming = false
    @State private var isUnconfirmed = false
    @Environment(\.openURL) private var openURL
    private let account = ChatGPTAccount.shared

    var body: some View {
        control
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityIdentifiers.ChatGPT.accountRow)
            .sheet(isPresented: $isAsking) { ChatGPTConsentSheet(use: .librarian) }
            .confirmationDialog(
                NSLocalizedString("Sign out of ChatGPT?", comment: "ChatGPT: sign-out confirmation"),
                isPresented: $isConfirming, titleVisibility: .visible
            ) {
                Button(NSLocalizedString("Sign Out", comment: "Sign out button"), role: .destructive) {
                    withHapticFeedback {}
                    Task { isUnconfirmed = await !account.signOut() }
                }
            } message: {
                Text(NSLocalizedString(
                    "The Librarian, the summaries and the credits go back to this device.",
                    comment: "ChatGPT: what signing out changes"
                ))
            }
            .alert(
                NSLocalizedString("Signed Out on This Device", comment: "ChatGPT: OpenAI did not confirm the sign-out"),
                isPresented: $isUnconfirmed
            ) {
                Button(NSLocalizedString("OK", comment: "OK button")) { withHapticFeedback {} }
            } message: {
                Text(NSLocalizedString(
                    "OpenAI did not confirm it. To be sure, remove Ondelia in ChatGPT’s settings.",
                    comment: "ChatGPT: OpenAI did not confirm the sign-out"
                ))
            }
    }

    @ViewBuilder
    private var control: some View {
        if account.isConnected {
            menu
        } else {
            Button {
                withHapticFeedback { isAsking = true }
            } label: {
                row(NSLocalizedString("Not connected", comment: "AudiobookShelf status: signed out"), opensMenu: false)
            }
        }
    }

    private func row(_ status: String, opensMenu: Bool) -> some View {
        SettingsRow(title: "ChatGPT", icon: "bubble.left.and.text.bubble.right") {
            HStack(spacing: 6) {
                SettingsValue(text: status, chevron: false)
                if opensMenu {
                    Image(systemName: "chevron.up.chevron.down")
                        .scaledSymbol(12, weight: .medium)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private var menu: some View {
        Menu {
            if let usage = ChatGPTAccount.usageURL {
                Button { openURL(usage) } label: { Label(Self.usageTitle, systemImage: "gauge.with.dots.needle.33percent") }
            }
            Button(role: .destructive) {
                withHapticFeedback { isConfirming = true }
            } label: {
                Label(NSLocalizedString("Sign Out", comment: "Sign out button"), systemImage: "rectangle.portrait.and.arrow.right")
            }
        } label: {
            row(NSLocalizedString("Connected", comment: "AudiobookShelf status: signed in"), opensMenu: true)
        }
    }

    static var usageTitle: String { NSLocalizedString("Manage Usage", comment: "ChatGPT: open the page about the plan's limits") }
}
