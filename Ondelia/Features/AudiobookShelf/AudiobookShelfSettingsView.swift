import AudiobookShelfClient
import SwiftUI

/// Sign in to AudiobookShelf servers, then browse them to stream or download books.
struct AudiobookShelfSettingsView: View {
    private let service = AudiobookShelfService.shared

    @AppStorage(AudiobookShelfCatalog.enabledKey) private var showsInLibrary = false
    @AppStorage(AudiobookShelfService.Defaults.tapAction) private var tapAction = AudiobookShelfService.TapAction.stream
    @AppStorage(AudiobookShelfService.Defaults.hidesFinished) private var hidesFinished = true
    @AppStorage(AudiobookShelfService.Defaults.wifiOnly) private var downloadsOverWiFiOnly = false
    @AppStorage(AudiobookShelfService.Defaults.downloadsNext) private var downloadsNext = false
    @Environment(\.isFoldSplit) private var isFoldSplit

    /// Around the fold, what the right half shows.
    private enum Pick: Hashable { case server(String), add }
    @State private var picked: Pick?

    /// The tapped row while it exists, else the first server, else the sign-in form.
    private var current: Pick {
        if case .server(let id) = picked, service.account(id: id) == nil { return firstPick }
        return picked ?? firstPick
    }

    private var firstPick: Pick { service.accounts.first.map { .server($0.id) } ?? .add }

    var body: some View {
        FoldSplit {
            // iPhone Duo (design 15a): the servers and the settings they share on the left,
            // the picked server, or the sign-in form, on the right.
            List {
                serversSection
                if !service.accounts.isEmpty { settingsSections.cardRows() }
            }
        } secondary: {
            switch current {
            case .server(let id):
                AudiobookShelfServerView(accountID: id, besideList: true).id(id)
            case .add:
                List {
                    Section {} header: { FoldPaneTitle(NSLocalizedString("Add Server", comment: "AudiobookShelf settings: sign in to another server")) }
                    AudiobookShelfSignInSections(prefill: service.accounts.isEmpty) {
                        picked = service.accounts.last.map { .server($0.id) }
                    }
                    .cardRows()
                }
            }
        } fallback: {
            List {
                if service.accounts.isEmpty {
                    AudiobookShelfSignInSections(prefill: true).cardRows()
                } else {
                    serversSection
                    settingsSections.cardRows()
                }
            }
        }
        .navigationTitle("AudiobookShelf")
        .navigationBarTitleDisplayMode(isFoldSplit ? .large : .inline)
        .onPageBackground()
    }

    private var serversSection: some View {
        Section {
            ForEach(service.accounts) { account in
                if isFoldSplit {
                    Button { withHapticFeedback { picked = .server(account.id) } } label: { serverLabel(account) }
                        .accessibilityAddTraits(current == .server(account.id) ? .isSelected : [])
                        .listRowBackground(pickedBackground(current == .server(account.id)))
                } else {
                    NavigationLink {
                        AudiobookShelfServerView(accountID: account.id)
                    } label: {
                        serverLabel(account)
                    }
                    .cardRows()
                }
            }
            if isFoldSplit {
                Button { withHapticFeedback { picked = .add } } label: { addServerLabel }
                    .accessibilityAddTraits(current == .add ? .isSelected : [])
                    .listRowBackground(pickedBackground(current == .add))
            } else {
                NavigationLink {
                    AddServerView()
                } label: {
                    addServerLabel
                }
                .cardRows()
            }
        } header: {
            Text(NSLocalizedString("Servers", comment: "AudiobookShelf settings section: signed-in servers"))
        }
    }

    private func serverLabel(_ account: AudiobookShelfAccount) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            let needsSignIn = service.needsSignIn(account)
            Label(account.displayName, systemImage: needsSignIn ? "exclamationmark.circle" : "checkmark.circle.fill")
                .foregroundStyle(Color.primaryText)
            Text(needsSignIn
                ? NSLocalizedString("Sign in again", comment: "AudiobookShelf: the server asks for a new sign-in")
                : account.username)
                .font(.caption)
                .foregroundStyle(needsSignIn ? Color.hardcoverAmber : Color.quietText)
        }
    }

    private var addServerLabel: some View {
        Label(NSLocalizedString("Add Server", comment: "AudiobookShelf settings: sign in to another server"), systemImage: "plus")
    }

    /// The row whose detail the right half shows.
    private func pickedBackground(_ isPicked: Bool) -> Color {
        isPicked ? .chosenAccent.opacity(0.2) : .calmFill
    }

    @ViewBuilder private var settingsSections: some View {
        Section {
            Toggle(
                NSLocalizedString("Show Server Audiobooks in Library", comment: "AudiobookShelf setting: blend server books into the Library"),
                isOn: $showsInLibrary
            )
            Toggle(
                NSLocalizedString("Hide Finished Books", comment: "AudiobookShelf setting: leave server books finished on the server out of the shelves"),
                isOn: $hidesFinished
            )
        } header: {
            Text(NSLocalizedString("Library", comment: "AudiobookShelf library picker"))
        } footer: {
            let shelf = showsInLibrary
                ? NSLocalizedString(
                    "Every book of your server library appears in Library, Search and Collections.",
                    comment: "AudiobookShelf settings footer, server books shown in the Library"
                )
                : NSLocalizedString(
                    "Your server's books are in Library, under AudiobookShelf. Downloaded books play offline.",
                    comment: "AudiobookShelf settings: where the server books are"
                )
            let finished = NSLocalizedString(
                "Hide Finished Books leaves out the books your server has as finished.",
                comment: "AudiobookShelf settings footer: hide finished books"
            )
            Text(verbatim: "\(shelf) \(finished)")
        }

        Section {
            Picker(NSLocalizedString("Tap Action", comment: "AudiobookShelf setting: what tapping a server book does"), selection: $tapAction) {
                Text(NSLocalizedString("Stream", comment: "AudiobookShelf: stream item button"))
                    .tag(AudiobookShelfService.TapAction.stream)
                Text(NSLocalizedString("Download", comment: "AudiobookShelf: download item button"))
                    .tag(AudiobookShelfService.TapAction.download)
            }
        } footer: {
            Text(NSLocalizedString(
                "What tapping a book that is not on this device does. A long press offers the other.",
                comment: "AudiobookShelf settings footer: tap action"
            ))
        }

        Section {
            Toggle(isOn: $downloadsOverWiFiOnly) {
                Text(NSLocalizedString("Download over Wi-Fi Only", comment: "AudiobookShelf setting: keep downloads off mobile data"))
                Text(NSLocalizedString(
                    "Turned off, downloads also use mobile data. A change applies to the next ones.",
                    comment: "AudiobookShelf settings: explains Download over Wi-Fi Only"
                ))
                .foregroundStyle(Color.quietText)
            }
            Toggle(isOn: $downloadsNext) {
                Text(NSLocalizedString("Download Next Audiobook", comment: "AudiobookShelf setting: download what plays next ahead of time"))
                Text(NSLocalizedString(
                    "On its own, during the last hour of the one playing.",
                    comment: "AudiobookShelf settings: explains Download Next Audiobook"
                ))
                .foregroundStyle(Color.quietText)
            }
        } header: {
            Text(NSLocalizedString("Downloads", comment: "AudiobookShelf settings section: downloads"))
        } footer: {
            Text(NSLocalizedString(
                "Adding an audiobook to Up Next does not download it. If it is still on the server when its turn comes, it streams.",
                comment: "AudiobookShelf settings footer: downloads"
            ))
        }
    }
}

/// Signs in to one more server, then goes back to the list.
private struct AddServerView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List { AudiobookShelfSignInSections { dismiss() }.cardRows() }
            .navigationTitle(NSLocalizedString("Add Server", comment: "AudiobookShelf settings: sign in to another server"))
            .navigationBarTitleDisplayMode(.inline)
            .onPageBackground()
    }
}

#Preview("AudiobookShelf Settings") {
    NavigationStack {
        AudiobookShelfSettingsView()
    }
}
