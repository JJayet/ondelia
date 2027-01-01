import LibraryModels
import SwiftUI
import UIKit

// The steps of the first launch, bottom of the screen up: a title, a few words, what to do.

struct OnboardingWelcomeStep: View {
    let onContinue: () -> Void

    var body: some View {
        OnboardingTitle(text: NSLocalizedString("Your audiobooks, yours alone", comment: "Onboarding: welcome title"))
            .risesIn(after: 0.15)
        OnboardingBody(text: String(
            format: NSLocalizedString(
                "No account, no ads. Your books stay on your %@.",
                comment: "Onboarding: welcome body. %@ is iPhone, iPad or Mac"
            ),
            UIDevice.current.kindName
        ))
        .risesIn(after: 0.3)
        OnboardingButton(
            title: NSLocalizedString("Get Started", comment: "Onboarding: first button"), action: onContinue
        )
        .padding(.top, 26)
        .risesIn(after: 0.45)
    }
}

struct OnboardingLookStep: View {
    /// Set on the way out: iOS says so in an alert each time an icon changes.
    @Binding var appIcon: AppIcon
    let onContinue: () -> Void

    var body: some View {
        OnboardingTitle(text: NSLocalizedString("In your colors", comment: "Onboarding: colors title"))
            .risesIn(after: 0.1)
        OnboardingBody(text: NSLocalizedString(
            "The whole app takes on the color you choose.", comment: "Onboarding: colors body"
        ))
        .risesIn(after: 0.18)
        AccentDots(popsIn: true)
            // The first and last circles line up with the text, past their finger room.
            .padding(.horizontal, -5)
            .padding(.top, 18)

        if AppIcon.canChange {
            VStack(alignment: .leading, spacing: 12) {
                Text(NSLocalizedString("App Icon", comment: "App icon setting label"))
                    .scaledFont(15, weight: .semibold)
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 18)
                AppIconRow(selection: appIcon, side: 66) { appIcon = $0 }
            }
            .padding(.top, 15)
            .padding(.bottom, 16)
            .background(Color.calmFill, in: .rect(cornerRadius: 26))
            .clipShape(.rect(cornerRadius: 26))
            .padding(.horizontal, -8)
            .padding(.top, 16)
            .risesIn(after: 0.42)
        }

        OnboardingButton(
            title: NSLocalizedString("Continue", comment: "Onboarding: next step button"), action: onContinue
        )
        .padding(.top, 20)
        .risesIn(after: 0.52)
    }
}

struct OnboardingBooksStep: View {
    enum Source { case mac, server }

    @Binding var expanded: Source?
    @Binding var address: String
    var isAddressFocused: FocusState<Bool>.Binding
    /// Books are held over the window, on a Mac.
    let isDropTargeted: Bool
    let onPickFiles: () -> Void
    let onConnect: () -> Void
    let onLater: () -> Void

    private let manager = AudiobookManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingTitle(text: NSLocalizedString("Where are your books?", comment: "Onboarding: import title"))
            .padding(.bottom, 10)
            .risesIn(after: 0.1)

        // On a Mac, they are in its files already: dragged here, or chosen.
        if Platform.isMac {
            OnboardingDropZone(isTargeted: isDropTargeted, action: onPickFiles)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .risesIn(after: 0.2)
        } else {
            filesRow.risesIn(after: 0.2)
            airDropRow.risesIn(after: 0.28)
        }

        OnboardingSourceRow(
            systemImage: "server.rack",
            title: NSLocalizedString("On my server", comment: "Onboarding: import source"),
            subtitle: "AudiobookShelf",
            isExpanded: expanded == .server,
            hasDivider: false,
            action: { toggle(.server) }
        ) { serverForm }
        .risesIn(after: 0.36)

        if manager.isImporting {
            ImportingIndicatorView(manager: manager)
                .padding(.vertical, 8)
                .transition(.opacity)
        }

        OnboardingLink(title: NSLocalizedString("Later", comment: "Onboarding: leave without books"), action: onLater)
            .padding(.top, 6)
            .risesIn(after: 0.46)
    }

    private var filesRow: some View {
        OnboardingSourceRow(
            systemImage: "folder",
            title: NSLocalizedString("In Files or iCloud Drive", comment: "Onboarding: import source"),
            subtitle: NSLocalizedString("Audio files or a ZIP", comment: "Onboarding: what can be picked in Files"),
            action: onPickFiles
        ) {}
    }

    private var airDropRow: some View {
        OnboardingSourceRow(
            systemImage: "laptopcomputer",
            title: NSLocalizedString("On my Mac", comment: "Onboarding: import source"),
            subtitle: NSLocalizedString("Send them with AirDrop", comment: "Onboarding: import source detail"),
            isExpanded: expanded == .mac,
            action: { toggle(.mac) }
        ) {
            Text(String(
                format: NSLocalizedString(
                    "Right-click your files, then Share, AirDrop and this %1$@. %2$@ opens by itself.",
                    comment: "Onboarding: how to AirDrop. %1$@ is iPhone or iPad, %2$@ the app's name"
                ),
                UIDevice.current.kindName, OnboardingView.appName
            ))
            .scaledFont(15)
            .lineSpacing(3)
            .foregroundStyle(Color.ink.opacity(0.88))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func toggle(_ source: Source) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            expanded = expanded == source ? nil : source
        }
    }

    private var serverForm: some View {
        let label = NSLocalizedString("Server Address", comment: "AudiobookShelf server URL field")
        let isEmpty = address.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .scaledFont(14)
                .foregroundStyle(Color.ink.opacity(0.78))
                .padding(.bottom, 7)
                .contentShape(.rect)
                .onTapGesture { isAddressFocused.wrappedValue = true }
                .accessibilityHidden(true)
            RowOrColumn(spacing: 9, columnSpacing: 10) {
                TextField(
                    label,
                    text: $address,
                    prompt: Text(NSLocalizedString("books.example.com", comment: "Onboarding: example of a server's address"))
                )
                .scaledFont(16)
                .foregroundStyle(Color.ink)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused(isAddressFocused)
                .onSubmit { if !isEmpty { onConnect() } }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                // The field itself is only as tall as its text: the rest of the box takes the taps
                // that miss it.
                .background {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.calmFill)
                        .strokeBorder(Color.ink.opacity(0.34), lineWidth: 0.5)
                        .contentShape(.rect)
                        .onTapGesture { isAddressFocused.wrappedValue = true }
                }
                .accessibilityLabel(label)

                Button {
                    withHapticFeedback { onConnect() }
                } label: {
                    Text(NSLocalizedString("Connect", comment: "Onboarding: go to the server's sign-in"))
                        .scaledFont(15, weight: .bold)
                        .foregroundStyle(Color.onAccent)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Color.chosenAccent, in: .rect(cornerRadius: 22))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isEmpty)
                .opacity(isEmpty ? 0.5 : 1)
            }
        }
    }
}

/// The books just imported are there.
struct OnboardingArrivedStep: View {
    let books: [AudiobookModel]
    let onListen: () -> Void
    let onLibrary: () -> Void

    var body: some View {
        OnboardingTitle(text: String(
            format: NSLocalizedString("Your %d books are here", comment: "Onboarding: after an import, how many books"),
            books.count
        ))
        .risesIn(after: 0.7)
        OnboardingBody(text: message)
            .risesIn(after: 0.82)
        OnboardingButton(
            title: books.count > 1
                ? NSLocalizedString("Listen to the First One", comment: "Onboarding: play the first imported book")
                : NSLocalizedString("Listen Now", comment: "Onboarding: play the imported book"),
            action: onListen
        )
        .padding(.top, 26)
        .risesIn(after: 0.95)
        OnboardingLink(title: OnboardingArrivedStep.libraryTitle, action: onLibrary)
            .risesIn(after: 1.05)
    }

    static var libraryTitle: String {
        NSLocalizedString("See My Library", comment: "Onboarding: leave for the Library")
    }

    /// Only what is true of these files: not every one carries a cover and chapters.
    private var message: String {
        let isComplete = books.allSatisfy { $0.coverImageData != nil && !$0.chapters.isEmpty }
        return isComplete
            ? NSLocalizedString(
                "The covers and chapters were in your files. There is nothing else to set up.",
                comment: "Onboarding: after an import"
            )
            : NSLocalizedString("There is nothing else to set up.", comment: "Onboarding: after an import")
    }
}

/// The server's books are there.
struct OnboardingServerStep: View {
    /// 0 until the server has listed them.
    let bookCount: Int
    let onLibrary: () -> Void

    var body: some View {
        OnboardingTitle(text: NSLocalizedString("Your server is connected", comment: "Onboarding: after signing in"))
            .risesIn(after: 0.7)
        OnboardingBody(text: message)
            .risesIn(after: 0.82)
        OnboardingButton(title: OnboardingArrivedStep.libraryTitle, action: onLibrary)
            .padding(.top, 26)
            .padding(.bottom, 12)
            .risesIn(after: 0.95)
    }

    private var message: String {
        guard bookCount > 0 else {
            return NSLocalizedString(
                "Its books are in your library, to stream or to download.",
                comment: "Onboarding: after signing in, before the server's books are counted"
            )
        }
        return String(
            format: NSLocalizedString(
                "Its %d books are in your library, to stream or to download.",
                comment: "Onboarding: after signing in, how many books the server has"
            ),
            bookCount
        )
    }
}

extension UIDevice {
    /// What the listener calls it. An iPad app on a Mac answers iPad.
    var kindName: String { Platform.isMac ? "Mac" : model }
}
