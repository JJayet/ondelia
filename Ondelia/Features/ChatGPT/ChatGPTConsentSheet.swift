import AuthenticationServices
import SwiftUI

/// What changes, what leaves and what stays, before the listener's ChatGPT is used for something. It goes
/// through the sign-in on the way when there is none yet.
struct ChatGPTConsentSheet: View {
    let use: ChatGPTAccount.Use
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSigningIn = false
    /// They said yes for the first time: the sheet stays to say what that changes.
    @State private var isWelcoming = false
    @State private var errorMessage: String?
    private let account = ChatGPTAccount.shared

    static var openAITitle: String { NSLocalizedString("What Goes to OpenAI", comment: "ChatGPT consent: what is sent") }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(closeIdentifier: AccessibilityIdentifiers.ChatGPT.closeButton) {
                if isWelcoming {
                    ChatGPTLogo(size: 44)
                } else {
                    Text(title).scaledFont(22, weight: .bold).accessibilityAddTraits(.isHeader)
                }
            }
            ScrollView {
                Group { if isWelcoming { welcome } else { consent } }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
            }
        }
        .tintedSheet()
        .presentationDetents([.fraction(0.68), .large])
        .alert(
            NSLocalizedString("Sign-in Failed", comment: "Hardcover sign-in failure alert title"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            presenting: errorMessage
        ) { _ in
            Button(NSLocalizedString("OK", comment: "OK button")) { withHapticFeedback {} }
        } message: { message in
            Text(message)
        }
    }

    private var consent: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(points, id: \.title) { point in
                VStack(alignment: .leading, spacing: 3) {
                    Text(point.title).scaledFont(16, weight: .semibold)
                    Text(point.text).scaledFont(14.5).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 13)
                .accessibilityElement(children: .combine)
                .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.16)).frame(height: 0.5) }
            }
            Text(NSLocalizedString(
                "It uses your ChatGPT plan, which you manage in ChatGPT’s settings. Ondelia stays free.",
                comment: "ChatGPT consent: who pays"
            ))
            .scaledFont(14.5)
            .foregroundStyle(.secondary)
            .padding(.top, 13)
            .padding(.bottom, 16)

            Button {
                withHapticFeedback {}
                Task { await accept() }
            } label: {
                ZStack {
                    HStack(spacing: 8) {
                        ChatGPTLogo(size: 24, isOnContrast: true)
                        Text(NSLocalizedString("Continue with ChatGPT", comment: "ChatGPT consent: accept, and sign in"))
                    }
                    .opacity(isSigningIn ? 0 : 1)
                    if isSigningIn { ProgressView().tint(colorScheme == .dark ? .black : .white) }
                }
            }
            // One of the two looks OpenAI allows its button.
            .buttonStyle(.capsule(.contrast, height: 52))
            .disabled(isSigningIn)
            .accessibilityIdentifier(AccessibilityIdentifiers.ChatGPT.continueButton)

            Button(refusal) { withHapticFeedback { dismiss() } }
                .buttonStyle(.plain)
                .scaledFont(16, weight: .semibold)
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.top, 4)
        }
    }

    /// Said once, on the first yes.
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(NSLocalizedString("You’re Using Your ChatGPT Plan", comment: "ChatGPT: title, once, after the first sign-in"))
                .scaledFont(22, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            Text(NSLocalizedString(
                "What you ask of ChatGPT in Ondelia counts towards your plan. In ChatGPT’s settings, you can see what it uses and set a limit.",
                comment: "ChatGPT: said once, after the first sign-in"
            ))
            .scaledFont(16)
            .foregroundStyle(.secondary)
            .padding(.top, 6)
            .padding(.bottom, 22)
            Button(NSLocalizedString("Got It", comment: "Dismiss the skip length tip")) { withHapticFeedback { dismiss() } }
                .buttonStyle(.capsule(height: 52))
                .accessibilityIdentifier(AccessibilityIdentifiers.ChatGPT.gotItButton)
            if let usage = ChatGPTAccount.usageURL {
                Link(destination: usage) {
                    Text(ChatGPTAccountRow.usageTitle)
                        .scaledFont(16, weight: .semibold)
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .padding(.top, 4)
            }
        }
    }

    private func accept() async {
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            if !account.isConnected {
                try await account.signIn { page, scheme in
                    try await webAuthenticationSession.authenticate(using: page, callbackURLScheme: scheme)
                }
            }
            account.setAnswers(true, for: use)
            if account.takeWelcome() { withAnimation { isWelcoming = true } } else { dismiss() }
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // The listener closed the page: not an error worth an alert.
        } catch is CancellationError {
            // They said no on it.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - What it says

    private var title: String {
        switch use {
        case .librarian: NSLocalizedString("Connect ChatGPT", comment: "The Librarian: answer with the listener's ChatGPT")
        case .recap, .credits:
            NSLocalizedString("Use Your ChatGPT Plan", comment: "Recap and credits: title of the consent to use ChatGPT for them")
        }
    }

    private var refusal: String {
        switch use {
        case .librarian: NSLocalizedString("Not Now", comment: "Skip a suggestion")
        case .recap, .credits:
            NSLocalizedString("Stay on This Device", comment: "Recap and credits: keep doing it on the device")
        }
    }

    private var points: [(title: String, text: String)] {
        switch use {
        case .librarian:
            [
                (
                    NSLocalizedString("What Changes", comment: "ChatGPT consent: what the listener gets"),
                    NSLocalizedString(
                        "It can recommend any book, talks more freely, and looks for tidbits about your books on the web.",
                        comment: "ChatGPT consent, for the Librarian"
                    )
                ),
                (
                    Self.openAITitle,
                    NSLocalizedString(
                        "Your messages, your books with their authors and narrators, how far you are in them, and what it remembers about you.",
                        comment: "ChatGPT consent, for the Librarian: what is sent"
                    )
                ),
                (
                    NSLocalizedString("What Stays Here", comment: "ChatGPT consent: what is not sent"),
                    NSLocalizedString("Your audio files and your bookmarks.", comment: "ChatGPT consent, for the Librarian: what is not sent")
                )
            ]
        case .recap:
            [
                (
                    Self.openAITitle,
                    NSLocalizedString(
                        "The text of the chapters you listen to, to write their summary.",
                        comment: "ChatGPT consent, for the recap: what is sent"
                    )
                ),
                (
                    NSLocalizedString("What Stays Here", comment: "ChatGPT consent: what is not sent"),
                    NSLocalizedString(
                        "The audio files, your library and your ChatGPT sign-in.",
                        comment: "ChatGPT consent, for the recap: what is not sent"
                    )
                ),
                (
                    NSLocalizedString("What It Uses", comment: "ChatGPT consent, for the recap: the share of the plan"),
                    NSLocalizedString(
                        "Part of your plan. You set the limit in ChatGPT’s settings.",
                        comment: "ChatGPT consent, for the recap: the share of the plan"
                    )
                )
            ]
        case .credits:
            [
                (
                    NSLocalizedString("What Changes", comment: "ChatGPT consent: what the listener gets"),
                    NSLocalizedString(
                        "This device goes by names and by phrases it knows, in English and French. ChatGPT understands what is said.",
                        comment: "ChatGPT consent, for the credits"
                    )
                ),
                (
                    Self.openAITitle,
                    NSLocalizedString(
                        "The words heard where credits may be: at the start and end of the book, and in its short chapters. Also its title, author, narrator and chapter titles.",
                        comment: "ChatGPT consent, for the credits: what is sent"
                    )
                ),
                (
                    NSLocalizedString("What Stays Here", comment: "ChatGPT consent: what is not sent"),
                    NSLocalizedString(
                        "The audio files, the rest of the book and your ChatGPT sign-in.",
                        comment: "ChatGPT consent, for the credits: what is not sent"
                    )
                )
            ]
        }
    }
}

/// OpenAI's own file, in black or in white: its terms allow no other colour, and nothing drawn over it.
/// The room it needs around it is part of the file.
struct ChatGPTLogo: View {
    /// On a button that is black on a light page, and white on a dark one.
    var isOnContrast = false
    @ScaledMetric private var size: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    init(size: CGFloat, isOnContrast: Bool = false) {
        _size = ScaledMetric(wrappedValue: size)
        self.isOnContrast = isOnContrast
    }

    var body: some View {
        Image((colorScheme == .dark) == isOnContrast ? "ChatGPT/Logo-Black" : "ChatGPT/Logo-White")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Who does it: this device, or the listener's ChatGPT, which asks before anything leaves.
struct ChatGPTPicker: View {
    let title: String
    let use: ChatGPTAccount.Use
    @State private var isAsking = false
    private let account = ChatGPTAccount.shared

    var body: some View {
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
        .sheet(isPresented: $isAsking) { ChatGPTConsentSheet(use: use) }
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
                row(NSLocalizedString("Not connected", comment: "AudiobookShelf status: signed out"))
            }
        }
    }

    private func row(_ status: String) -> some View {
        SettingsRow(title: "ChatGPT", icon: "bubble.left.and.text.bubble.right") { SettingsValue(text: status) }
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
            row(NSLocalizedString("Connected", comment: "AudiobookShelf status: signed in"))
        }
    }

    static var usageTitle: String { NSLocalizedString("Manage Usage", comment: "ChatGPT: open the page about the plan's limits") }
}
