import SwiftUI

/// A collection as a compact tile: a stack of covers, the name, the count
/// and length, and a progress hairline, on the Library's Collections strip.
struct CollectionTileView: View {
    let group: CollectionGroup
    let onOpen: () -> Void
    /// nil fills a grid cell.
    var width: CGFloat? = 200
    /// Larger on iPad and Mac.
    var coverSize: CGFloat = 62

    var body: some View {
        let card = group.card
        Button {
            withHapticFeedback { onOpen() }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                CollectionCovers(sources: card.covers, size: coverSize, overlap: 37 / 62, collection: group.id)

                Text(group.name)
                    .scaledFont(14.5, weight: .semibold)
                    .wrapsWhenLarge()
                    .padding(.top, 11)

                Text(card.summary)
                    .scaledFont(12.5)
                    .foregroundStyle(Color.quietText)
                    .wrapsWhenLarge()
                    .padding(.top, 3)

                ProgressLine(value: group.progressFraction, height: 4)
                    .padding(.top, 9)
            }
            .multilineTextAlignment(.leading)
            .padding(13)
            .frame(width: width, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .contentShape(Rectangle())
            .card(cornerRadius: 22)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(group.name)
        .accessibilityValue(group.spoken(card))
    }
}
