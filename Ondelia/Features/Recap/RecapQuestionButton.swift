import SwiftUI

/// "A question about the story?", under it and over its people.
struct RecapQuestionButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            HStack(spacing: 14) {
                LibrarianOrb(size: 24)
                Text(NSLocalizedString("A question about the story?", comment: "The story so far: opens the questions"))
                    .scaledFont(16, weight: .semibold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .scaledSymbol(13, weight: .bold)
                    .foregroundStyle(Color.quietText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 58)
            .card(cornerRadius: 29)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Recap.questionButton)
    }
}
