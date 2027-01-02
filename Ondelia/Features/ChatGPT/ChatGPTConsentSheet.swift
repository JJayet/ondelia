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
            // One of its own for each, or the welcome opens as far down as the consent was read.
            .id(isWelcoming)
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
                    Text(point.text).scaledFont(14.5).foregroundStyle(Color.quietText)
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
            .foregroundStyle(Color.quietText)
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

            Button { withHapticFeedback { dismiss() } } label: {
                Text(refusal).scaledFont(16, weight: .semibold).frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.text)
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
            .foregroundStyle(Color.quietText)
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
                        "Your messages, your books with their authors, narrators and series, how far you are in them, those in “Up Next”, the collections of your server, and what it remembers about you.",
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
                        "The text of the chapters you listen to and your questions about the story, to sum it up and answer you.",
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
