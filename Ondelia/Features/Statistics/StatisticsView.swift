import SwiftUI

/// The Stats tab: the time listened first, then the streak, the finished audiobooks and the
/// badges. The other ways of slicing the log are behind "Your Year".
struct StatisticsView: View {
    let statistics: ReadingStatistics
    @State private var chartPeriod = ListeningStats.Period.week
    @State private var chartSelection: Date?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.isShortScreen) private var isShortScreen

    var body: some View {
        // Computed once per body: every part below slices the same sessions.
        let stats = statistics.stats
        NavigationStack {
            // iPhone Duo around its fold: the time listened on the left, the rest on the right.
            FoldSplit {
                ScrollView {
                    chart(stats, barsHeight: 210, totalSize: 44).padding(16)
                }
            } secondary: {
                ScrollView {
                    VStack(spacing: 22) {
                        cards(stats)
                        MilestonesGridView(statistics: statistics, stats: stats)
                    }
                    .padding(16)
                }
            } fallback: {
                GeometryReader { geometry in
                    ScrollView {
                        if horizontalSizeClass == .regular, geometry.size.width >= WideLayout.minimumWidth {
                            wide(stats, width: geometry.size.width)
                        } else {
                            VStack(spacing: 22) {
                                chart(stats, barsHeight: isShortScreen ? 118 : 138, totalSize: 42)
                                cards(stats)
                                MilestonesGridView(statistics: statistics, stats: stats)
                            }
                            .padding(16)
                            .frame(maxWidth: 640)
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .background(PageBackground())
            .scrollContentBackground(.hidden)
            .navigationTitle(NSLocalizedString("Statistics", comment: "Statistics view title"))
            .navigationBarTitleDisplayMode(.large)
        }
    }

    /// iPad and Mac: all of it on one screen, the badges six to a row.
    private func wide(_ stats: ListeningStats, width: CGFloat) -> some View {
        VStack(spacing: 26) {
            HStack(alignment: .bottom, spacing: WideLayout.spacing(48, in: width)) {
                chart(stats, barsHeight: 220, totalSize: 54)
                cards(stats).frame(width: WideLayout.leading(360, in: width))
            }
            MilestonesGridView(statistics: statistics, stats: stats, columns: 6)
        }
        .padding(.horizontal, WideLayout.margin)
        .padding(.vertical, 16)
        .frame(maxWidth: 1200)
        .frame(maxWidth: .infinity)
    }

    private func chart(_ stats: ListeningStats, barsHeight: CGFloat, totalSize: CGFloat) -> some View {
        ListeningChartView(
            stats: stats, monthlyGoal: statistics.monthlyGoal, barsHeight: barsHeight, totalSize: totalSize,
            period: $chartPeriod, selected: $chartSelection
        )
    }

    private func cards(_ stats: ListeningStats) -> some View {
        VStack(spacing: 12) {
            streakCard
            rows(stats)
        }
    }

    private var streakCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            RowOrColumn(alignment: .firstTextBaseline, spacing: 9, columnSpacing: 0) {
                Text(String(
                    format: NSLocalizedString("%d days", comment: "Stats: the current streak, before \"in a row\""),
                    statistics.currentStreak
                ))
                .scaledFont(26, weight: .bold)
                .tracking(-0.6)
                Text(NSLocalizedString("in a row", comment: "Stats: after the current streak, as in \"12 days\""))
                    .scaledFont(15, weight: .medium)
            }
            Text(String(
                format: NSLocalizedString("Your best streak: %d days.", comment: "Stats: under the current streak"),
                statistics.longestStreak
            ))
            .scaledFont(14.5)
            .foregroundStyle(.primary.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .card()
        .accessibilityElement(children: .combine)
    }

    private func rows(_ stats: ListeningStats) -> some View {
        let year = stats.calendar.component(.year, from: stats.now)
        return VStack(spacing: 0) {
            NavigationLink {
                FinishedBooksView(statistics: statistics)
            } label: {
                row(
                    NSLocalizedString("Books Finished", comment: "Stats: row and page, the audiobooks listened to the end"),
                    value: String(
                        format: NSLocalizedString("%d this year", comment: "Snapshot: books finished this year"),
                        stats.completedThisYear
                    )
                )
                .overlay(alignment: .bottom) { RowHairline() }
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Statistics.finishedRow)
            NavigationLink {
                YearView(statistics: statistics, year: year)
            } label: {
                row(YearView.title(year), value: "")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Statistics.yearRow)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .padding(.vertical, 2)
        .card()
    }

    private func row(_ title: String, value: String) -> some View {
        HStack(spacing: 12) {
            RowOrColumn(spacing: 12, columnSpacing: 2) {
                Text(title).scaledFont(16, weight: .medium).frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty { Text(value).scaledFont(15.5).foregroundStyle(.primary.opacity(0.78)) }
            }
            .multilineTextAlignment(.leading)
            RowChevron()
        }
        .padding(.vertical, 4)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

#Preview("Statistics") {
    StatisticsView(statistics: ReadingStatistics(store: .preview))
}
