import SwiftUI

/// The audiobooks listened to the end: how many, how long one takes, then each with its date.
struct FinishedBooksView: View {
    let statistics: ReadingStatistics

    var body: some View {
        let stats = statistics.stats
        let finishes = Array(stats.finishes.reversed())
        ScrollView {
            VStack(spacing: 16) {
                CompletedCard(stats: stats, legacyBooks: statistics.booksCompleted - stats.booksCompleted)
                if !finishes.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(finishes, id: \.id) { finish in
                            RowOrColumn(spacing: 12, columnSpacing: 2) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(finish.title).scaledFont(16, weight: .medium).lineLimit(2)
                                    if let author = finish.author, !author.isEmpty {
                                        Text(author).scaledFont(14).foregroundStyle(Color.quietText).lineLimit(2)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Text(finish.startedAt.formatted(date: .abbreviated, time: .omitted))
                                    .scaledFont(14)
                                    .foregroundStyle(Color.quietText)
                            }
                            .padding(.vertical, 10)
                            .frame(minHeight: 54)
                            .overlay(alignment: .bottom) {
                                if finish.id != finishes.last?.id { RowHairline() }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 2)
                    .card()
                }
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .onPageBackground()
        .navigationTitle(NSLocalizedString("Books Finished", comment: "Stats: row and page, the audiobooks listened to the end"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Finished") {
    NavigationStack { FinishedBooksView(statistics: ReadingStatistics(store: .preview)) }
}
