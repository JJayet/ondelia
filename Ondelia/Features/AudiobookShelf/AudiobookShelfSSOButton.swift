import AudiobookShelfClient
import AuthenticationServices
import SwiftUI

/// Signs in through a server's identity provider, in the system's sheet. The sheet catches the
/// way back itself, so nothing reaches `onOpenURL`.
struct AudiobookShelfSSOButton: View {
    let server: URL
    /// What the server calls it; nil: the app's own words.
    let title: String?
    let headers: [String: String]
    @Binding var error: String?
    var onSignedIn: @MainActor () async -> Void = {}

    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var isSigningIn = false

    var body: some View {
        Button {
            withHapticFeedback {}
            Task { await signIn() }
        } label: {
            HStack {
                Text(title ?? NSLocalizedString("Single Sign-On", comment: "AudiobookShelf: sign in through the server's identity provider"))
                if isSigningIn {
                    Spacer()
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity)
        }
        .disabled(isSigningIn)
    }

    private func signIn() async {
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            let request = try await AudiobookShelfHeaders.$trial.withValue(headers) {
                try await AudiobookShelfAPI.beginSSO(server: server)
            }
            let callback = try await webAuthenticationSession.authenticate(
                using: request.page,
                callbackURLScheme: AudiobookShelfAPI.ssoCallbackScheme
            )
            try await AudiobookShelfService.shared.signIn(with: request, callback: callback, headers: headers)
            error = nil
            await onSignedIn()
        } catch let failure as ASWebAuthenticationSessionError where failure.code == .canceledLogin {
            // The listener closed the sheet: nothing went wrong.
        } catch {
            self.error = error.localizedDescription
        }
    }
}
