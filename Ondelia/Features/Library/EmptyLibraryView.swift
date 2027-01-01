import SwiftUI

struct EmptyLibraryView: View {
    let onImport: () -> Void
    /// Offered only once signed in to AudiobookShelf.
    var onAudiobookShelf: (() -> Void)?

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "books.vertical")
                .font(.system(size: 80))
                .foregroundStyle(Color.quietText)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(
                    NSLocalizedString(
                        "Your library is empty",
                        comment: "Empty library title"
                    )
                )
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(Color.primaryText)

                Text(
                    NSLocalizedString(
                        "Import your first audiobook to get started",
                        comment: "Empty library instructions"
                    )
                )
                .font(.body)
                .foregroundStyle(Color.quietText)
                .multilineTextAlignment(.center)
            }

            Button(NSLocalizedString("Import Audiobook", comment: "Import button title"), systemImage: "plus.circle") {
                withHapticFeedback { onImport() }
            }
            .foregroundStyle(Color.onAccent)
            .buttonStyle(.glassProminent)
            // The glass button drops the icon unless asked to keep it.
            .labelStyle(.titleAndIcon)

            if let onAudiobookShelf, AudiobookShelfService.shared.isSignedIn {
                Button(
                    NSLocalizedString("Browse AudiobookShelf", comment: "Empty library: open the AudiobookShelf server"),
                    systemImage: "server.rack"
                ) {
                    withHapticFeedback { onAudiobookShelf() }
                }
                .buttonStyle(.glass)
                .labelStyle(.titleAndIcon)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

#Preview("Empty Library View") {
    EmptyLibraryView {}
}
