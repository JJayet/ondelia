import AudiobookShelfClient
import SwiftUI

/// A scrolling grid of server books at the library's grid density. `onReachEnd` pages.
struct AudiobookShelfBookGrid: View {
    let items: [AudiobookShelfAPI.Item]
    var showsSequence = false
    var onReachEnd: ((AudiobookShelfAPI.Item) -> Void)?

    var body: some View {
        ScrollView {
            AudiobookShelfBookGridContent(items: items, showsSequence: showsSequence, onReachEnd: onReachEnd)
                .padding(16)
        }
        .onPageBackground()
        .environment(\.audiobookShelfLibraryBooks, AudiobookShelfService.shared.libraryBooks)
    }
}

/// The grid itself, for callers that already scroll.
struct AudiobookShelfBookGridContent: View {
    let items: [AudiobookShelfAPI.Item]
    var showsSequence = false
    /// A fixed column count, for a half screen; nil follows the library's grid density.
    var columns: Int?
    var onReachEnd: ((AudiobookShelfAPI.Item) -> Void)?

    @AppStorage("library.gridColumns") private var storedColumns = 3
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var gridColumns: Int { LibraryView.gridColumns(for: columns ?? storedColumns, at: dynamicTypeSize) }

    var body: some View {
        let spacing: CGFloat = gridColumns >= 4 ? 10 : 16
        LazyVGrid(
            columns: columns.map { _ in Array(repeating: GridItem(.flexible(), spacing: spacing), count: gridColumns) }
                ?? [GridItem(.adaptive(minimum: 300 / CGFloat(gridColumns)), spacing: spacing)],
            spacing: spacing
        ) {
            ForEach(items) { item in
                Group {
                    if let collapsed = item.collapsedSeries {
                        AudiobookShelfCollapsedSeriesTile(item: item, series: collapsed, columns: gridColumns)
                    } else {
                        AudiobookShelfBookTile(item: item, columns: gridColumns, showsSequence: showsSequence)
                    }
                }
                .onAppear { onReachEnd?(item) }
            }
        }
    }
}

/// A whole series standing in the book grid, when the list folds series: the first book's
/// cover on a stack, the series name and its count.
struct AudiobookShelfCollapsedSeriesTile: View {
    let item: AudiobookShelfAPI.Item
    let series: AudiobookShelfAPI.Item.CollapsedSeries
    var columns = 2

    var body: some View {
        NavigationLink(value: AudiobookShelfRoute.series(AudiobookShelfAPI.Series(id: series.id, name: series.name))) {
            VStack(alignment: .leading, spacing: 8) {
                AudiobookShelfCover(item: item.id, title: series.name)
                    .background(alignment: .top) {
                        // The stack: two card edges peeking above the cover.
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.quaternary)
                            .padding(.horizontal, 10)
                            .offset(y: -6)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Label(String(series.numBooks), systemImage: "books.vertical.fill")
                            .scaledFont(11, weight: .bold)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 22)
                            .background(.black.opacity(0.55), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(6)
                    }

                Text(series.name)
                    .scaledFont(columns >= 3 ? 11.5 : 12.5, weight: .semibold)
                    .lineLimit(columns >= 4 ? 1 : 2)
                    .multilineTextAlignment(.leading)

                if columns < 4 {
                    Text(String(
                        format: NSLocalizedString("%d books", comment: "AudiobookShelf: number of books in a series or by an author"),
                        series.numBooks
                    ))
                    .scaledFont(11)
                    .foregroundStyle(Color.quietText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
        .audiobookShelfDownloadAllMenu(
            .series(AudiobookShelfAPI.Series(id: series.id, name: series.name)), name: series.name
        )
    }
}
