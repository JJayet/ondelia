import AudiobookShelfClient
import SwiftUI

/// The address, port, username and password of a server to sign in to, and the buttons.
/// `onSignedIn` runs once the server accepted them.
struct AudiobookShelfSignInSections: View {
    var prefill = false
    /// Already typed elsewhere.
    var address = ""
    var onSignedIn: () -> Void = {}

    private let service = AudiobookShelfService.shared
    @State private var server = ""
    /// Optional: replaces any port in the address. Empty means the scheme's default.
    @State private var port = ""
    @State private var username = ""
    @State private var password = ""
    @State private var headers: [AudiobookShelfHeaderField] = []
    /// What the server at the typed address accepts, once it answered.
    @State private var options = AudiobookShelfAPI.SignInOptions()
    @State private var isSigningIn = false
    @State private var error: String?
    private enum Field { case server, username, password }
    @FocusState private var focused: Field?

    /// What the server is asked again for when it changes.
    private struct Lookup: Equatable {
        let server: URL?
        let headers: [String: String]
    }

    private var usableHeaders: [String: String] { AudiobookShelfHeaders.usable(headers.map { ($0.name, $0.value) }) }
    private var isPortValid: Bool { port.isEmpty || Int(port).map { (1...65535).contains($0) } == true }
    private var serverURL: URL? {
        isPortValid ? AudiobookShelfAPI.serverURL(from: server, port: Int(port)) : nil
    }
    /// Why the buttons below do not answer.
    private var addressProblem: String? {
        if !isPortValid {
            return NSLocalizedString("The port is a number from 1 to 65535.", comment: "AudiobookShelf sign-in: port out of range")
        }
        guard serverURL == nil, !server.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return AudiobookShelfAPI.Failure.invalidServer.errorDescription
    }

    var body: some View {
        Section {
            TextField(
                NSLocalizedString("Server Address", comment: "AudiobookShelf server URL field"),
                text: $server,
                prompt: Text(verbatim: "https://abs.example.com")
            )
            // With a prompt, the title no longer reaches VoiceOver: only the example URL did.
            .accessibilityLabel(NSLocalizedString("Server Address", comment: "AudiobookShelf server URL field"))
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focused, equals: .server)
            .submitLabel(.next)
            .onSubmit { focused = options.takesPassword ? .username : nil }
            .task(id: Lookup(server: serverURL, headers: usableHeaders)) { await lookUpOptions() }

            TextField(
                NSLocalizedString("Port", comment: "AudiobookShelf server port field"),
                text: $port,
                prompt: Text(NSLocalizedString("Port (optional)", comment: "AudiobookShelf server port field placeholder"))
            )
            .accessibilityLabel(NSLocalizedString("Port", comment: "AudiobookShelf server port field"))
            .keyboardType(.numberPad)

            DisclosureGroup(NSLocalizedString("Custom Headers", comment: "AudiobookShelf: extra HTTP headers for a server")) {
                AudiobookShelfHeaderRows(fields: $headers)
            }
        } header: {
            Text(NSLocalizedString("Server", comment: "AudiobookShelf settings section: server"))
        } footer: {
            if let addressProblem {
                Text(addressProblem).foregroundStyle(Color.deleteRed)
            } else if !headers.isEmpty {
                AudiobookShelfHeadersFooter()
            }
        }
        .onAppear {
            if server.isEmpty { server = address }
            // The last server signed out of, to sign in again.
            guard prefill, server.isEmpty else { return }
            server = UserDefaults.standard.string(forKey: AudiobookShelfService.Defaults.server) ?? ""
            username = UserDefaults.standard.string(forKey: AudiobookShelfService.Defaults.username) ?? ""
        }

        if options.takesPassword {
            Section {
                TextField(NSLocalizedString("Username", comment: "AudiobookShelf username field"), text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .username)
                    .submitLabel(.next)
                    .onSubmit { focused = .password }

                SecureField(NSLocalizedString("Password", comment: "AudiobookShelf password field"), text: $password)
                    .textContentType(.password)
                    .focused($focused, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(signIn)
            } header: {
                Text(NSLocalizedString("Account", comment: "AudiobookShelf settings section: account"))
            } footer: {
                if error == nil {
                    Text(NSLocalizedString(
                        "Sign in to your AudiobookShelf server to download its books.",
                        comment: "AudiobookShelf sign-in section footer"
                    ))
                }
            }
        }

        Section {
            if options.takesPassword {
                Button(action: signIn) {
                    AudiobookShelfSignInLabel(
                        title: NSLocalizedString("Sign In", comment: "AudiobookShelf sign-in button"),
                        isBusy: isSigningIn
                    )
                }
                .disabled(isSigningIn || serverURL == nil || username.isEmpty)
            }
            if options.takesSSO, let serverURL {
                AudiobookShelfSSOButton(
                    server: serverURL, title: options.ssoTitle, headers: usableHeaders, error: $error, onSignedIn: signedIn
                )
            }
        } footer: {
            if let error { AudiobookShelfSignInError(message: error) }
        }
    }

    /// Asks the server how it lets people in. A server that does not answer keeps the password
    /// form: signing in then says what is wrong.
    private func lookUpOptions() async {
        options = .init()
        // Not on every letter of the address.
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled, let serverURL, !server.isEmpty else { return }
        let found = await AudiobookShelfHeaders.$trial.withValue(usableHeaders) {
            try? await AudiobookShelfAPI.signInOptions(server: serverURL)
        }
        guard !Task.isCancelled, let found else { return }
        withAnimation { options = found }
    }

    private func signIn() {
        guard !isSigningIn, !username.isEmpty, let serverURL else { return }
        withHapticFeedback {}
        // Gone for the try: the same words again are then a new answer.
        error = nil
        Task {
            isSigningIn = true
            defer { isSigningIn = false }
            do {
                try await service.signIn(to: serverURL, username: username, password: password, headers: usableHeaders)
                password = ""
                await signedIn()
            } catch {
                self.error = AudiobookShelfAPI.signInMessage(for: error)
            }
        }
    }

    private func signedIn() async {
        await AudiobookShelfCatalog.shared.refresh()
        onSignedIn()
    }
}

/// The words of a sign-in button, which stay in place while it works.
struct AudiobookShelfSignInLabel: View {
    let title: String
    let isBusy: Bool

    var body: some View {
        Text(title)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) {
                if isBusy { ProgressView() }
            }
    }
}

/// Why a sign-in failed: read out as it comes, and copied for whoever runs the server.
struct AudiobookShelfSignInError: View {
    let message: String

    var body: some View {
        Text(message)
            .foregroundStyle(Color.deleteRed)
            .textSelection(.enabled)
            .onChange(of: message, initial: true) { AccessibilityNotification.Announcement(message).post() }
    }
}
