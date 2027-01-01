import LibraryModels
import SwiftUI

/// A chapter on the audiobook's page: heard, being heard, or still to come.
struct BookChapterLine: View {
    let chapter: ChapterListItem
    let isHeard: Bool
    let isCurrent: Bool
    let onTap: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var numberWidth: CGFloat = 26

    var body: some View {
        Button {
            withHapticFeedback { onTap() }
        } label: {
            HStack(spacing: 14) {
                Text(verbatim: "\(chapter.number)")
                    .scaledFont(13.5)
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? AnyShapeStyle(Color.chosenAccent) : AnyShapeStyle(Color.quietText))
                    .lineLimit(1)
                    .frame(minWidth: numberWidth, alignment: .trailing)
                RowOrColumn(spacing: 14, columnSpacing: 2) {
                    Text(chapter.displayTitle)
                        .scaledFont(15, weight: isCurrent ? .bold : .medium)
                        .wrapsWhenLarge()
                        .truncationMode(.middle)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isCurrent {
                        Text(NSLocalizedString("In Progress", comment: "Filter: books in progress"))
                            .scaledFont(13, weight: .semibold)
                    } else if isHeard {
                        Image(systemName: "checkmark")
                            .scaledSymbol(13, weight: .bold)
                            .foregroundStyle(Color.quietText)
                            .accessibilityLabel(NSLocalizedString("Listened", comment: "Book page: a chapter already heard"))
                    }
                }
            }
            .foregroundStyle(isCurrent ? AnyShapeStyle(Color.chosenAccent) : AnyShapeStyle(.primary))
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
