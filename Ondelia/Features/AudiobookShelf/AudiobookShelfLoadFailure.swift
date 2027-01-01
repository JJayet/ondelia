import SwiftUI

/// In the place of what a server was asked for and did not give: why, and another try.
struct AudiobookShelfLoadFailure: View {
    var title = NSLocalizedString("Couldn't Load Library", comment: "AudiobookShelf load failure title")
    let message: String
    let retry: @MainActor () async -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message).foregroundStyle(Color.quietText)
        } actions: {
            Button {
                withHapticFeedback {}
                Task { await retry() }
            } label: {
                Text(NSLocalizedString("Try Again", comment: "Retry loading button")).scaledFont(15, weight: .semibold)
            }
            .buttonStyle(.text)
            .accentText()
        }
    }
}
