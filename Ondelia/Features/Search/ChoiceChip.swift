import SwiftUI

/// One choice of a short row of them, filled when it is the one made.
struct ChoiceChip: View {
    let title: String
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button { withHapticFeedback { choose() } } label: {
            Text(title)
                .scaledFont(13, weight: .semibold)
                .lineLimit(1)
                .foregroundStyle(isChosen ? Color.onAccent : Color.primary)
                .padding(.horizontal, 16)
                .frame(minHeight: 34)
                .background(isChosen ? Color.chosenAccent : Color.quietFill, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
