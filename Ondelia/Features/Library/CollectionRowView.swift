import AudiobookShelfClient
import SwiftUI

/// A Collection as a row of the Collections screen: a stack of covers, the name, what kind it
/// is, the count and length, and the progress.
struct CollectionRowView: View {
    let group: CollectionGroup

    var body: some View {
        let card = group.card
        HStack(spacing: 13) {
            RowOrColumn(spacing: 13) {
                CollectionCovers(sources: card.covers, size: 46, overlap: 27 / 46, collection: group.id)
                    .frame(width: 84, alignment: .leading)

                VStack(alignment: .leading, spacing: 0) {
                    Text(group.name)
                        .scaledFont(14.5, weight: .semibold)
                        .wrapsWhenLarge()
                    Text(kind)
                        .scaledFont(11.5)
                        .foregroundStyle(Color.quietText)
                        .padding(.top, 2)
                    HStack(spacing: 5) {
                        if group.serverSeries != nil { Image(systemName: "icloud").accessibilityHidden(true) }
                        Text(card.summary)
                    }
                    .scaledFont(11.5)
                    .foregroundStyle(Color.quietText)
                    .wrapsWhenLarge()
                    .padding(.top, 3)
                    if group.progressFraction > 0 {
                        HStack(spacing: 8) {
                            ProgressLine(value: group.progressFraction, height: 3)
                            Text(group.progressFraction, format: .percent.precision(.fractionLength(0)))
                                .scaledFont(11, weight: .medium).monospacedDigit()
                                .foregroundStyle(Color.quietText)
                        }
                        .padding(.top, 7)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            RowChevron()
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var kind: String {
        if let server = group.serverSeries {
            return server.isServerCollection
                ? NSLocalizedString("Collection · server", comment: "Collections screen: a collection from an AudiobookShelf server")
                : NSLocalizedString("Series · server", comment: "Collections screen: a series from an AudiobookShelf server")
        }
        return group.isSeries
            ? NSLocalizedString("Series · Hardcover", comment: "Collections screen: a series from Hardcover")
            : NSLocalizedString("My Collection", comment: "Collections screen: a hand-made collection")
    }
}

/// A server collection or series with nothing of it in the Library yet: dimmed, and the count
/// says so.
struct ServerOnlyCollectionRowView: View {
    let series: AudiobookShelfAPI.Series

    var body: some View {
        HStack(spacing: 13) {
            RowOrColumn(spacing: 13) {
                CollectionCovers(sources: series.coverSources, size: 46, overlap: 27 / 46)
                    .frame(width: 84, alignment: .leading)
                    .opacity(0.55)

                VStack(alignment: .leading, spacing: 0) {
                    Text(series.name)
                        .scaledFont(14.5, weight: .semibold)
                        .wrapsWhenLarge()
                    Text(series.isServerCollection
                        ? NSLocalizedString("Collection · server", comment: "Collections screen: a collection from an AudiobookShelf server")
                        : NSLocalizedString("Series · server", comment: "Collections screen: a series from an AudiobookShelf server"))
                        .scaledFont(11.5)
                        .padding(.top, 2)
                    HStack(spacing: 5) {
                        Image(systemName: "icloud").accessibilityHidden(true)
                        Text(String(
                            format: NSLocalizedString("%d books · none here", comment: "Collections screen: server books, none of them in the Library"),
                            series.books?.count ?? 0
                        ))
                    }
                    .scaledFont(11.5)
                    .padding(.top, 3)
                }
                .foregroundStyle(Color.quietText)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            RowChevron()
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
