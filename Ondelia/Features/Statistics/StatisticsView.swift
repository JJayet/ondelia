import SwiftUI

/// The Stats tab: the time listened first, then the streak, the finished audiobooks and the
/// badges. The other ways of slicing the log are behind "Your Year".
struct StatisticsView: View {
    let statistics: ReadingStatistics

    var body: some View {
        // Computed once per body: every part below slices the same sessions.
        let stats = statistics.stats
        NavigationStack {
            // iPhone Duo around its fold: the time listened on the left, the rest on the right.
            FoldSplit {
                ScrollView {
                    VStack(spacing: 22) {
                        ListeningChartView(stats: stats, monthlyGoal: statistics.monthlyGoal)
                        streakCard
                    }
                    .padding(16)
                }
            } secondary: {
                ScrollView {
                    VStack(spacing: 22) {
                        rows(stats)
                        MilestonesGridView(statistics: statistics, stats: stats)
                    }
                    .padding(16)
                }
            } fallback: {
                ScrollView {
                    VStack(spacing: 22) {
                        ListeningChartView(stats: stats, monthlyGoal: statistics.monthlyGoal)
                        VStack(spacing: 12) {
                            streakCard
                            rows(stats)
                        }
                        MilestonesGridView(statistics: statistics, stats: stats)
                    }
                    .padding(16)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
            }
            .background(PageBackground())
            .scrollContentBackground(.hidden)
            .navigationTitle(NSLocalizedString("Statistics", comment: "Statistics view title"))
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var streakCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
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
            Text(title).scaledFont(16, weight: .medium)
            Spacer(minLength: 0)
            Text(value).scaledFont(15.5).foregroundStyle(.primary.opacity(0.78))
            RowChevron()
        }
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

#Preview("Statistics") {
    StatisticsView(statistics: ReadingStatistics(store: .preview))
}
