import SwiftUI

/// Account and automation settings for the Hardcover integration.
struct HardcoverSettingsView: View {
    private let service = HardcoverService.shared

    @AppStorage(HardcoverService.Defaults.autoMatch) private var autoMatch = false
    @AppStorage(HardcoverService.Defaults.autoAddWantToRead) private var autoAddWantToRead = true
    @AppStorage(HardcoverService.Defaults.readingThreshold) private var readingThreshold = 1.0

    @AppStorage(HardcoverService.Defaults.needsSignIn) private var needsSignIn = false

    /// Mirrors `service.isLinked`, which is not observable: re-read after signing in or out.
    @State private var isLinked = false
    @State private var isRefreshing = false
    /// What the last refresh found, for the row's footer.
    @State private var lastResult: HardcoverService.MetadataRefresh?
    @State private var isConfirmingSignOut = false
    @Environment(\.isFoldSplit) private var isFoldSplit

    var body: some View {
        FoldSplit {
            // iPhone Duo (design 15d): the account on the left, what it automates on the right.
            List {
                accountSection.listRowBackground(isLinked && !needsSignIn ? Color.calmFill : .clear)
                if isLinked {
                    metadataSection.cardRows()
                    signOutSection.cardRows()
                }
            }
        } secondary: {
            List {
                automationSection.cardRows()
                progressSection.cardRows()
            }
        } fallback: {
            List {
                Group {
                    accountSection
                    automationSection
                    progressSection
                    if isLinked {
                        metadataSection
                        signOutSection
                    }
                }
                .cardRows()
            }
        }
        .navigationTitle("Hardcover")
        .navigationBarTitleDisplayMode(isFoldSplit ? .large : .inline)
        .onPageBackground()
        .onAppear { isLinked = service.isLinked }
    }

    private var accountSection: some View {
        Section {
            if isLinked, !needsSignIn {
                Label(
                    NSLocalizedString("Connected to Hardcover", comment: "Hardcover account row when signed in"),
                    systemImage: "checkmark.circle.fill"
                )
                .foregroundStyle(Color.primaryText)
            } else if isFoldSplit {
                // Sized to its label (design 15d), not a list row's width.
                HardcoverSignInButton(title: signInTitle, fillsWidth: false) { isLinked = service.isLinked }
                    .buttonStyle(.glass)
            } else {
                HardcoverSignInButton(title: signInTitle) { isLinked = service.isLinked }
                    .foregroundStyle(Color.primaryText)
            }
        } header: {
            Text(NSLocalizedString("Account", comment: "Hardcover settings section: account"))
        } footer: {
            if needsSignIn {
                Text(NSLocalizedString(
                    "Hardcover no longer accepts this sign-in, or the app needs a new permission. Until you sign in again, your listening is not sent to Hardcover.",
                    comment: "Hardcover account section footer when the sign-in is refused"
                ))
            } else if !isLinked {
                Text(NSLocalizedString(
                    "Sign in to track what you listen to on your Hardcover profile and find series.",
                    comment: "Hardcover account section footer"
                ))
            }
        }
    }

    private var signInTitle: String {
        needsSignIn
            ? NSLocalizedString("Sign in again", comment: "AudiobookShelf: the server asks for a new sign-in")
            : NSLocalizedString("Sign in with Hardcover", comment: "Hardcover sign-in button")
    }

    private var automationSection: some View {
        Section {
            Toggle(isOn: $autoMatch) {
                Label(
                    NSLocalizedString("Match New Books", comment: "Hardcover auto-match toggle"),
                    systemImage: "wand.and.sparkles"
                )
                .foregroundStyle(Color.primaryText)
            }

            Toggle(isOn: $autoAddWantToRead) {
                Label(
                    NSLocalizedString("Add to Want to Read", comment: "Hardcover want-to-read toggle"),
                    systemImage: "bookmark"
                )
                .foregroundStyle(Color.primaryText)
            }
        } header: {
            Text(NSLocalizedString("Automation", comment: "Hardcover settings section: automation"))
        } footer: {
            let matching = NSLocalizedString(
                "Imported books, and server books as they join your Library, are matched to their closest Hardcover result. A book that matches the same result as another book in the same import is left unmatched.",
                comment: "Hardcover automation section footer"
            )
            let wanting = NSLocalizedString(
                "With Add to Want to Read, linking a book also puts it on your Want to Read shelf on Hardcover, unless it is already on one of your shelves.",
                comment: "Hardcover automation section footer: what Add to Want to Read writes"
            )
            Text(verbatim: "\(matching) \(wanting)")
        }
    }

    private var progressSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(NSLocalizedString("Started At", comment: "Hardcover reading threshold label"))
                        .foregroundStyle(Color.primaryText)
                    Spacer()
                    Text(readingThreshold / 100, format: .percent.precision(.fractionLength(0)))
                        .foregroundStyle(Color.quietText)
                        .monospacedDigit()
                }

                Slider(value: $readingThreshold, in: 1...99, step: 1)
                    .accessibilityLabel(NSLocalizedString(
                        "Started At", comment: "Hardcover reading threshold label"
                    ))
                    .accessibilityValue(Text(readingThreshold / 100, format: .percent.precision(.fractionLength(0))))
            }
        } header: {
            Text(NSLocalizedString("Progress", comment: "Hardcover settings section: progress"))
        } footer: {
            Text(NSLocalizedString(
                "How far into a book counts as started. Passing it marks the book as currently reading on Hardcover; finishing it marks the book as read.",
                comment: "Hardcover progress section footer"
            ))
        }
    }

    private var metadataSection: some View {
        Section {
            Button {
                withHapticFeedback {}
                Task {
                    isRefreshing = true
                    defer { isRefreshing = false }
                    let result = await service.refreshMetadata(for: AudiobookManager.shared.audiobooks)
                    lastResult = result
                    AccessibilityNotification.Announcement(result.summary).post()
                }
            } label: {
                HStack {
                    Label(
                        NSLocalizedString("Refresh All Metadata", comment: "Hardcover metadata refresh button"),
                        systemImage: "arrow.trianglehead.2.clockwise"
                    )
                    .foregroundStyle(Color.primaryText)
                    Spacer()
                    if isRefreshing { ProgressView() }
                }
            }
            .disabled(isRefreshing)
        } header: {
            Text(NSLocalizedString("Metadata", comment: "Hardcover settings section: metadata"))
        } footer: {
            if let lastResult {
                Text(lastResult.summary)
            } else {
                Text(NSLocalizedString(
                    "Re-reads the series, summary, genres, moods and content warnings of every linked book.",
                    comment: "Hardcover metadata section footer"
                ))
            }
        }
    }

    private var signOutSection: some View {
        Section {
            Button(role: .destructive) {
                withHapticFeedback { isConfirmingSignOut = true }
            } label: {
                Text(NSLocalizedString("Sign Out", comment: "Hardcover sign-out button"))
                    .foregroundStyle(Color.deleteRed)
                    .frame(maxWidth: .infinity)
            }
            .alert(
                String(format: NSLocalizedString("Sign out of %@?", comment: "AudiobookShelf: sign-out confirmation, %@ is the server"), "Hardcover"),
                isPresented: $isConfirmingSignOut
            ) {
                Button(NSLocalizedString("Sign Out", comment: "Hardcover sign-out button"), role: .destructive) {
                    Task {
                        await service.signOut()
                        isLinked = service.isLinked
                    }
                }
                Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
            } message: {
                Text(NSLocalizedString(
                    "Your listening is no longer sent to Hardcover. Your books keep their summary and series.",
                    comment: "Hardcover: what signing out changes"
                ))
            }
        }
    }
}

#Preview("Hardcover Settings") {
    NavigationStack {
        HardcoverSettingsView()
    }
}
