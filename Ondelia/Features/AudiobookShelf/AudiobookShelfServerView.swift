import AudiobookShelfClient
import LibraryModels
import SwiftUI

/// One signed-in server: its account, whether its audiobooks are shown, which server library,
/// what is hidden, and signing out.
struct AudiobookShelfServerView: View {
    let accountID: String
    /// The right half of the server list around the fold (design 15a): titled in the list, and
    /// signing out stays here, at the bottom, rather than going back.
    var besideList = false

    private let service = AudiobookShelfService.shared
    @Environment(\.dismiss) private var dismiss
    @State private var libraries: [AudiobookShelfAPI.Library] = []
    @State private var password = ""
    @State private var isSigningIn = false
    @State private var signInError: String?
    @State private var signInOptions = AudiobookShelfAPI.SignInOptions()
    @State private var isConfirmingSignOut = false
    @AppStorage(AudiobookShelfCatalog.enabledKey) private var showsServersInLibrary = false

    private var account: AudiobookShelfAccount? { service.account(id: accountID) }

    var body: some View {
        if besideList {
            list.safeAreaInset(edge: .bottom) {
                if let account {
                    signOutButton(account)
                        .buttonStyle(.glass)
                        .tint(Color.deleteRed)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                }
            }
        } else {
            list
                .navigationTitle(account?.displayName ?? "AudiobookShelf")
                .navigationBarTitleDisplayMode(.inline)
                .background(PageBackground())
        }
    }

    private var list: some View {
        List {
            if let account {
                if besideList {
                    Section {} header: { FoldPaneTitle(account.displayName) }
                }
                sections(for: account).cardRows()
            }
        }
        // Again once signed in: the first try had no token to ask with.
        .task(id: account.map(service.needsSignIn)) {
            if let account, service.needsSignIn(account),
               let options = try? await AudiobookShelfAPI.signInOptions(server: account.server) { signInOptions = options }
            await loadLibraries()
        }
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func sections(for account: AudiobookShelfAccount) -> some View {
        if service.needsSignIn(account) { signInAgainSection(account) }

        Section {
            Label(
                account.server.absoluteString,
                systemImage: service.needsSignIn(account) ? "exclamationmark.circle" : "checkmark.circle.fill"
            )
                .foregroundStyle(Color.primaryText)
            Label(account.username, systemImage: "person")
                .foregroundStyle(Color.primaryText)
        } header: {
            Text(NSLocalizedString("Account", comment: "AudiobookShelf settings section: account"))
        }

        Section {
            Toggle(
                NSLocalizedString("Show in Library", comment: "AudiobookShelf server setting: blend this server's books into the Library"),
                isOn: Binding(
                    get: { account.showsInLibrary },
                    set: { shows in
                        service.setShowsInLibrary(shows, for: account.id)
                        Task { await AudiobookShelfCatalog.shared.refresh() }
                    }
                )
            )
            .disabled(!showsServersInLibrary)
            if libraries.count > 1 {
                Picker(
                    NSLocalizedString("Library", comment: "AudiobookShelf library picker"),
                    selection: Binding(
                        get: { account.library ?? libraries.first?.id ?? "" },
                        set: { library in
                            service.setLibrary(library, for: account.id)
                            Task { await AudiobookShelfCatalog.shared.refresh() }
                        }
                    )
                ) {
                    ForEach(libraries) { Text($0.name).tag($0.id) }
                }
            }
        } footer: {
            if !showsServersInLibrary {
                Text(NSLocalizedString(
                    "To show this server, first turn on “Show Server Audiobooks in Library” in the AudiobookShelf settings.",
                    comment: "AudiobookShelf server settings footer: why Show in Library is unavailable"
                ))
            } else if libraries.count > 1 {
                Text(NSLocalizedString(
                    "The server library to browse and download from.",
                    comment: "AudiobookShelf settings: which server library is used"
                ))
            }
        }

        Section {
            NavigationLink {
                AudiobookShelfHiddenView(account: account)
            } label: {
                LabeledContent(
                    NSLocalizedString("Hidden & Shown", comment: "AudiobookShelf settings: hide or show server entries"),
                    value: hiddenCount(on: account)
                )
            }
            NavigationLink(NSLocalizedString("Custom Headers", comment: "AudiobookShelf: extra HTTP headers for a server")) {
                AudiobookShelfHeadersView(account: account)
            }
        } footer: {
            Text(NSLocalizedString(
                "Hidden books, series and authors stay on the server and appear nowhere in Ondelia.",
                comment: "AudiobookShelf settings footer: hidden entries"
            ))
        }

        if !besideList {
            Section { signOutButton(account) }
        }
    }

    /// The password again, for a server that no longer takes what this device holds. Not a sign
    /// out and in: that would forget the server on every device.
    private func signInAgainSection(_ account: AudiobookShelfAccount) -> some View {
        Section {
            if signInOptions.takesPassword {
                SecureField(NSLocalizedString("Password", comment: "AudiobookShelf password field"), text: $password)
                    .textContentType(.password)
                    .submitLabel(.go)
                    .onSubmit { signInAgain(account) }
                Button { signInAgain(account) } label: {
                    AudiobookShelfSignInLabel(
                        title: NSLocalizedString("Sign In", comment: "AudiobookShelf sign-in button"),
                        isBusy: isSigningIn
                    )
                }
                .disabled(isSigningIn || password.isEmpty)
            }
            if signInOptions.takesSSO {
                AudiobookShelfSSOButton(
                    server: account.server,
                    title: signInOptions.ssoTitle,
                    headers: AudiobookShelfHeaders.headers(for: account.server),
                    error: $signInError
                ) {
                    await AudiobookShelfCatalog.shared.refresh(force: true)
                }
            }
        } header: {
            Text(NSLocalizedString("Sign in again", comment: "AudiobookShelf: the server asks for a new sign-in"))
        } footer: {
            if let signInError {
                AudiobookShelfSignInError(message: signInError)
            } else {
                Text(NSLocalizedString(
                    "AudiobookShelf 3 replaced the old sign-in. Enter your password once on each device; your books and progress stay as they are.",
                    comment: "AudiobookShelf server settings footer: why the server asks for the password again"
                ))
            }
        }
    }

    private func signInAgain(_ account: AudiobookShelfAccount) {
        guard !isSigningIn, !password.isEmpty else { return }
        withHapticFeedback {}
        signInError = nil
        Task {
            isSigningIn = true
            defer { isSigningIn = false }
            do {
                try await service.signIn(
                    to: account.server, username: account.username, password: password,
                    headers: AudiobookShelfHeaders.headers(for: account.server)
                )
                password = ""
                await AudiobookShelfCatalog.shared.refresh(force: true)
            } catch {
                signInError = AudiobookShelfAPI.signInMessage(for: error)
            }
        }
    }

    private func signOutButton(_ account: AudiobookShelfAccount) -> some View {
        Button(role: .destructive) {
            withHapticFeedback { isConfirmingSignOut = true }
        } label: {
            Text(NSLocalizedString("Sign Out", comment: "AudiobookShelf sign-out button"))
                .foregroundStyle(Color.deleteRed)
                .frame(maxWidth: .infinity)
                .frame(minHeight: besideList ? 36 : nil)
        }
        .alert(
            String(format: NSLocalizedString("Sign out of %@?", comment: "AudiobookShelf: sign-out confirmation, %@ is the server"), account.displayName),
            isPresented: $isConfirmingSignOut
        ) {
            Button(NSLocalizedString("Sign Out", comment: "AudiobookShelf sign-out button"), role: .destructive) {
                service.signOut(account)
                if !besideList { dismiss() }
            }
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
        } message: {
            Text(service.syncsAccount
                ? NSLocalizedString(
                    "Your other devices are signed out too. The audiobooks you downloaded stay; the others cannot be played until you sign in again.",
                    comment: "AudiobookShelf: sign-out confirmation, servers synced with iCloud"
                )
                : NSLocalizedString(
                    "The audiobooks you downloaded stay; the others cannot be played until you sign in again.",
                    comment: "AudiobookShelf: sign-out confirmation"
                ))
        }
    }

    /// Everything hidden on this server, for the row that leads to it.
    private func hiddenCount(on account: AudiobookShelfAccount) -> String {
        let hidden = AudiobookShelfHidden.shared
        let count = HiddenServerEntryModel.Kind.allCases.reduce(0) { $0 + hidden.hidden($1, on: account.id).count }
        return count == 0 ? "" : String(format: NSLocalizedString("%d hidden", comment: "AudiobookShelf settings: how many server entries are hidden"), count)
    }

    private func loadLibraries() async {
        guard let (server, token) = service.session(for: account) else { return }
        libraries = (try? await AudiobookShelfAPI.libraries(server: server, token: token)) ?? []
    }
}
