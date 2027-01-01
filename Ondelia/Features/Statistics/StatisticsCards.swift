import SwiftUI

/// Card chrome shared by every statistics section: an icon, its title, optional trailing detail, then whatever the
/// section draws.
struct StatCard<Trailing: View, Content: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RowOrColumn(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .scaledSymbol(13, weight: .semibold)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    SectionLabel(title).accessibilityAddTraits(.isHeader)
                }
                trailing
            }
            content
        }
        .padding(18)
        .card()
    }
}

/// Five buckets of the day, as one stacked bar and a list.
struct TimeOfDayCard: View {
    let stats: ListeningStats
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let buckets = stats.secondsByTimeOfDay
        let total = buckets.values.reduce(0, +)
        StatCard(symbol: "clock", title: NSLocalizedString("Time of Day", comment: "Statistics card")) {
            if let favourite = stats.favouriteTimeOfDay {
                Text(favourite.title)
                    .scaledFont(13, weight: .semibold)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 28)
                    .background(.quaternary, in: Capsule())
            }
        } content: {
            if total > 0 {
                GeometryReader { geometry in
                    HStack(spacing: 2) {
                        ForEach(ListeningStats.TimeOfDay.allCases) { bucket in
                            let share = (buckets[bucket] ?? 0) / total
                            if share > 0 {
                                Capsule()
                                    .fill(bucket.shade)
                                    .frame(width: max(geometry.size.width * share - 2, 4))
                            }
                        }
                    }
                }
                .frame(height: 10)
                .accessibilityHidden(true)
            }
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible()), count: dynamicTypeSize >= .xLarge ? 1 : 2), spacing: 8
            ) {
                ForEach(ListeningStats.TimeOfDay.allCases) { bucket in row(bucket, seconds: buckets[bucket] ?? 0) }
            }
        }
    }

    private func row(_ bucket: ListeningStats.TimeOfDay, seconds: TimeInterval) -> some View {
        HStack(spacing: 6) {
            // The same as in the bar over it.
            Circle().fill(bucket.shade).frame(width: 8, height: 8)
            Text(bucket.title).frame(maxWidth: .infinity, alignment: .leading)
            Text(seconds.hoursMinutesFormatted).foregroundStyle(Color.quietText)
        }
        .scaledFont(13)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

extension ListeningStats.TimeOfDay {
    @MainActor var shade: Color { Color.chosenAccent.opacity(1 - 0.16 * Double(rawValue)) }

    var title: String {
        switch self {
        case .morning: NSLocalizedString("Morning", comment: "Time of day: 5–12")
        case .afternoon: NSLocalizedString("Afternoon", comment: "Time of day: 12–17")
        case .evening: NSLocalizedString("Evening", comment: "Time of day: 17–21")
        case .lateNight: NSLocalizedString("Late Night", comment: "Time of day: 21–24")
        case .night: NSLocalizedString("Night", comment: "Time of day: 0–5")
        }
    }
}

/// Authors, narrators, genres: a numbered list with hours on the right.
struct RankedListCard: View {
    let title: String
    let symbol: String
    let rows: [ListeningStats.Ranked]
    var empty: String = NSLocalizedString("Nothing yet", comment: "Statistics: empty list")
    @ScaledMetric(relativeTo: .caption) private var badge: CGFloat = 22

    var body: some View {
        StatCard(symbol: symbol, title: title) { EmptyView() } content: {
            if rows.isEmpty {
                Text(empty).scaledFont(13).foregroundStyle(Color.quietText)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                HStack(spacing: 12) {
                    Text(verbatim: "\(index + 1)")
                        .scaledSymbol(12, weight: .bold)
                        .frame(width: min(badge, 40), height: min(badge, 40))
                        .background(.quaternary, in: Circle())
                    RowOrColumn(spacing: 12, columnSpacing: 2) {
                        Text(row.name)
                            .scaledFont(14, weight: .medium)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.seconds.hoursMinutesFormatted)
                            .scaledFont(13)
                            .foregroundStyle(Color.quietText)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Finished books: counts, how long a book takes, and the narrator finished most often.
struct CompletedCard: View {
    let stats: ListeningStats
    /// Completions counted before the log existed, added to the all-time figure only.
    let legacyBooks: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        StatCard(symbol: "checkmark.seal", title: NSLocalizedString("Completed Audiobooks", comment: "Statistics card")) { EmptyView() } content: {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible()), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2), spacing: 10
            ) {
                figure("\(stats.completedThisYear)", NSLocalizedString("This Year", comment: "Completed: this year"))
                figure("\(stats.booksCompleted + legacyBooks)", NSLocalizedString("All Time", comment: "Completed: all time"))
                figure(stats.fastestFinish.map(days) ?? "—", NSLocalizedString("Fastest", comment: "Completed: fastest finish"))
                figure(stats.averageFinish.map(days) ?? "—", NSLocalizedString("Avg Finish", comment: "Completed: average finish"))
            }
            if let top = stats.topNarratorByFinishes {
                RowOrColumn(spacing: 8, columnSpacing: 2) {
                    SectionLabel(NSLocalizedString("Top Narrator", comment: "Completed: most finished narrator"))
                    Text(String(format: NSLocalizedString("%@ · %d finished", comment: "Completed: narrator and count"), top.name, top.count))
                        .scaledFont(14, weight: .semibold)
                }
            }
        }
    }

    private func days(_ seconds: TimeInterval) -> String {
        let days = max(seconds / 86_400, 0.1)
        return String(format: NSLocalizedString("%@ days", comment: "Completed: duration in days"),
                      days.formatted(.number.precision(.fractionLength(days < 10 ? 1 : 0))))
    }

    private func figure(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).scaledFont(22, weight: .bold)
            SectionLabel(caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
