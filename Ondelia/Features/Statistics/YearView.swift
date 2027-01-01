import SwiftUI

/// A year of listening, one card per way of slicing its sessions.
struct YearView: View {
    let statistics: ReadingStatistics
    @State var year: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    static func title(_ year: Int) -> String {
        String(format: NSLocalizedString("Your Year %@", comment: "Stats: row and page, %@ is the year"), String(year))
    }

    var body: some View {
        let all = statistics.stats
        let stats = all.only(year: year)
        let isCurrent = year == all.calendar.component(.year, from: all.now)
        ScrollView {
            VStack(spacing: 16) {
                figures(stats, all: all, isCurrent: isCurrent)
                // Its twelve weeks are the last ones, whatever the year.
                if isCurrent { HeatmapCard(stats: all) }
                YearlyMixCard(months: stats.monthlyMix(ofYear: year))
                TimeOfDayCard(stats: stats)
                RankedListCard(title: NSLocalizedString("Top Authors", comment: "Statistics card"), symbol: "person.2", rows: stats.topAuthors)
                RankedListCard(title: NSLocalizedString("Top Narrators", comment: "Statistics card"), symbol: "waveform", rows: stats.topNarrators)
                RankedListCard(
                    title: NSLocalizedString("Genres", comment: "Statistics card"),
                    symbol: "sparkles",
                    rows: stats.genres,
                    empty: NSLocalizedString("Link books to Hardcover to see genres.", comment: "Statistics: genre card empty state")
                )
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .onPageBackground()
        .navigationTitle(Self.title(year))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            let years = all.years
            if years.count > 1 || years.first.map({ $0 != year }) == true {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(NSLocalizedString("Year", comment: "Stats: period"), selection: $year) {
                            ForEach(Set(years).union([year]).sorted(by: >), id: \.self) { Text(verbatim: "\($0)").tag($0) }
                        }
                    } label: {
                        Label(NSLocalizedString("Year", comment: "Stats: period"), systemImage: "calendar")
                    }
                }
            }
        }
    }

    private struct Figure {
        let title: String
        let value: String
        let detail: String
    }

    private func figures(_ stats: ListeningStats, all: ListeningStats, isCurrent: Bool) -> some View {
        var tiles = [
            Figure(
                title: NSLocalizedString("Listened", comment: "Snapshot tile"),
                value: stats.totalSeconds.hoursMinutesFormatted,
                detail: String(
                    format: NSLocalizedString("%@ in all", comment: "Stats: the time listened since the first day"),
                    statistics.formattedTotalTime
                )
            ),
            Figure(
                title: NSLocalizedString("Best Month", comment: "Snapshot tile"),
                value: stats.bestMonth.map { $0.month.formatted(.dateTime.month(.abbreviated)) } ?? "—",
                detail: stats.bestMonth.map { $0.seconds.hoursMinutesFormatted }
                    ?? NSLocalizedString("No listening yet", comment: "Snapshot: empty")
            ),
            Figure(
                title: NSLocalizedString("Avg Session", comment: "Snapshot tile"),
                value: stats.averageSession.hoursMinutesFormatted,
                detail: String(
                    format: NSLocalizedString("Longest %@", comment: "Snapshot: longest session"),
                    stats.longestSession.hoursMinutesFormatted
                )
            )
        ]
        if isCurrent {
            tiles.insert(
                Figure(
                    title: NSLocalizedString("This Week", comment: "Snapshot tile"),
                    value: all.thisWeek.hoursMinutesFormatted,
                    detail: weekDelta(all)
                ),
                at: 1
            )
        }
        return LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
            ),
            spacing: 14
        ) {
            ForEach(tiles, id: \.title) { tile in
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel(tile.title)
                    Text(tile.value)
                        .scaledFont(26, weight: .bold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(tile.detail)
                        .scaledFont(11.5)
                        .foregroundStyle(Color.quietText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .card(cornerRadius: 24)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func weekDelta(_ stats: ListeningStats) -> String {
        guard stats.lastWeek > 0 else {
            return NSLocalizedString("Nothing last week", comment: "Snapshot: no comparison")
        }
        let change = (stats.thisWeek - stats.lastWeek) / stats.lastWeek
        return String(
            format: NSLocalizedString("%@ vs last week", comment: "Snapshot: week over week change"),
            change.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always()))
        )
    }
}

#Preview("Year") {
    NavigationStack { YearView(statistics: ReadingStatistics(store: .preview), year: 2026) }
}
