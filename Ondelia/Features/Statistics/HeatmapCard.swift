import SwiftUI

/// Twelve weeks of days, GitHub style. Shade follows the day's share of the busiest day.
struct HeatmapCard: View {
    let stats: ListeningStats
    private static let weeks = 12

    var body: some View {
        let grid = stats.heatmap(weeks: Self.weeks)
        let peak = grid.joined().max() ?? 0
        let active = grid.joined().filter { $0 > 0 }.count
        StatCard(symbol: "calendar", title: NSLocalizedString("Listening Heatmap", comment: "Statistics card")) {
            Text(String(format: NSLocalizedString("%d active", comment: "Heatmap: active days count"), active))
                .scaledFont(12, weight: .semibold)
                .foregroundStyle(Color.quietText)
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    weekdays
                    ForEach(Array(grid.enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 4) {
                            ForEach(Array(week.enumerated()), id: \.offset) { _, seconds in
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(fill(seconds, peak: peak))
                                    .aspectRatio(1, contentMode: .fit)
                            }
                        }
                    }
                }
                dates
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                String(format: NSLocalizedString("%d active days in the last %d weeks", comment: "Heatmap accessibility"), active, Self.weeks)
            )
        }
    }

    /// The initial of each day, in a cell of its own beside its row.
    private var weekdays: some View {
        let initials = stats.calendar.veryShortStandaloneWeekdaySymbols
        let first = stats.calendar.firstWeekday - 1
        return VStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { day in
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Text(initials[(first + day) % initials.count])
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.quietText)
                    }
            }
        }
    }

    /// The first day of the grid, and the last.
    private var dates: some View {
        let calendar = stats.calendar
        let firstWeek = calendar.date(byAdding: .weekOfYear, value: 1 - Self.weeks, to: stats.now) ?? stats.now
        let start = calendar.dateInterval(of: .weekOfYear, for: firstWeek)?.start ?? firstWeek
        return HStack {
            Text(start, format: .dateTime.day().month(.abbreviated))
            Spacer()
            Text(stats.now, format: .dateTime.day().month(.abbreviated))
        }
        .scaledFont(12)
        .foregroundStyle(Color.quietText)
    }

    private func fill(_ seconds: TimeInterval, peak: TimeInterval) -> AnyShapeStyle {
        guard seconds >= 0 else { return AnyShapeStyle(.clear) }
        guard seconds > 0, peak > 0 else { return AnyShapeStyle(.quaternary) }
        return AnyShapeStyle(Color.chosenAccent.opacity(0.3 + 0.7 * min(seconds / peak, 1)))
    }
}
