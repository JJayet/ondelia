import Foundation

// MARK: - A sign-in Hardcover no longer takes
extension HardcoverService {
    /// Hardcover turned `refused` down, or it lacks a permission the app needs: the views under
    /// `Defaults.needsSignIn` invite the reader to sign in again. A reply to a token replaced
    /// since says nothing about the new one.
    func signInRefused(token refused: String) {
        guard refused == token else { return }
        askToSignIn()
    }

    func askToSignIn() {
        // Asked at every push while a book plays: written once, or each would redraw the views.
        guard !UserDefaults.standard.bool(forKey: Defaults.needsSignIn) else { return }
        Log.hardcover.info("Hardcover asks to sign in again")
        UserDefaults.standard.set(true, forKey: Defaults.needsSignIn)
    }

    /// Pure: whether signing in again can fix this reply. Any other 403 is about the request.
    nonisolated static func asksForSignIn(status: Int, error: String?) -> Bool {
        status == 401 || (status == 403 && error == "insufficient_scope")
    }
}
