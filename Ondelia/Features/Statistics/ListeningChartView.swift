import SwiftUI

/// The time listened over the week, the month or the year: the total, what it is out of, and a
/// bar for each part of it. Touching a bar puts its own time in the total's place.
struct ListeningChartView: View {
    let stats: ListeningStats
    let monthlyGoal: TimeInterval
    var barsHeight: CGFloat = 138
    var totalSize: CGFloat = 42

    /// Held by the page: resizing it replaces this chart with one of another size.
    @Binding var period: ListeningStats.Period
    @Binding var selected: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let bars = stats.bars(for: period)
        VStack(alignment: .leading, spacing: 0) {
            SegmentedChoice(
                title: NSLocalizedString("Period", comment: "Stats: what the chart covers"),
                choices: ListeningStats.Period.allCases,
                selection: period,
                name: { $0.title },
                onSelect: { choice in
                    period = choice
                    selected = nil
                }
            )
            .frame(maxWidth: totalSize > 50 ? 360 : .infinity)

            VStack(alignment: .leading, spacing: 14) {
                total(bars)
                chart(bars)
            }
            .padding(.top, 20)
            .padding(.horizontal, 6)
        }
    }

    // MARK: Total

    private func total(_ bars: [ListeningStats.Bar]) -> some View {
        let bar = bars.first { $0.id == selected }
        let seconds = bar?.seconds ?? bars.reduce(0) { $0 + $1.seconds }
        return VStack(alignment: .leading, spacing: 5) {
            Text(seconds.hoursMinutesFormatted)
                .scaledFont(totalSize, weight: .bold)
                .tracking(-1.5)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(bar.map { period.name(of: $0) } ?? caption(bars))
                .scaledFont(15)
                .foregroundStyle(.primary.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityIdentifiers.Statistics.listeningTotal)
    }

    private func caption(_ bars: [ListeningStats.Bar]) -> String {
        switch period {
        case .week:
            guard stats.today >= 60 else {
                return NSLocalizedString("this week", comment: "Stats: under the time listened")
            }
            return String(
                format: NSLocalizedString("this week, %@ of it today", comment: "Stats: under the time listened"),
                stats.today.hoursMinutesFormatted
            )
        case .month:
            return String(
                format: NSLocalizedString("in %@, out of a goal of %@", comment: "Stats: under the time listened, the month then the goal"),
                stats.now.formatted(.dateTime.month(.wide)), monthlyGoal.hoursMinutesFormatted
            )
        case .year:
            return String(
                format: NSLocalizedString("in %@, or %@ a month on average", comment: "Stats: under the time listened, the year then the average"),
                stats.now.formatted(.dateTime.year()), stats.monthlyAverage.hoursMinutesFormatted
            )
        }
    }

    // MARK: Bars

    private func chart(_ bars: [ListeningStats.Bar]) -> some View {
        let pace = period == .month ? stats.weeklyPace(for: monthlyGoal) : 0
        let peak = max(bars.map(\.seconds).max() ?? 0, pace)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(bars) { bar in column(bar, peak: peak) }
            }
            .overlay(alignment: .bottom) {
                if pace > 0, peak > 0 {
                    goalLine
                        .padding(.bottom, Self.labelHeight + barsHeight * CGFloat(pace / peak))
                        .allowsHitTesting(false)
                }
            }
            if pace > 0 { goalLegend(pace) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(NSLocalizedString("Listening time", comment: "Stats: the chart"))
    }

    private static let labelHeight: CGFloat = 28

    private func column(_ bar: ListeningStats.Bar, peak: TimeInterval) -> some View {
        let isSelected = selected == bar.id
        let height = bar.seconds > 0 && peak > 0 ? max(4, barsHeight * CGFloat(bar.seconds / peak)) : 0
        return Button {
            withHapticFeedback { selected = isSelected ? nil : bar.id }
        } label: {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                    .fill(.tint)
                    .opacity(selected == nil || isSelected ? 1 : 0.38)
                    .frame(width: period.barWidth * (totalSize > 50 ? 1.5 : 1), height: height)
                Rectangle().fill(.primary.opacity(0.28)).frame(height: 1)
                Text(period.label(of: bar, isShort: dynamicTypeSize.isAccessibilitySize))
                    .scaledFont(12.5, weight: isSelected ? .bold : .medium)
                    .foregroundStyle(.primary.opacity(isSelected ? 1 : 0.78))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.labelHeight - 1, alignment: .bottom)
            }
            .frame(maxWidth: .infinity)
            .frame(height: barsHeight + Self.labelHeight + 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: height)
        .accessibilityLabel(period.name(of: bar))
        .accessibilityValue(bar.seconds.hoursMinutesFormatted)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var goalLine: some View {
        HorizontalLine()
            .stroke(.primary.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    /// The month's bars are weeks, so its goal is drawn as what one week has to hold. Said under
    /// the chart: over it, the text would run across the bars.
    private func goalLegend(_ pace: TimeInterval) -> some View {
        HStack(spacing: 8) {
            goalLine.frame(width: 20)
            Text(String(
                format: NSLocalizedString("Goal: %@ a week", comment: "Stats: the line across the month's bars"),
                pace.hoursMinutesFormatted
            ))
            .scaledFont(12.5, weight: .medium)
            .foregroundStyle(.primary.opacity(0.78))
        }
    }
}

private struct HorizontalLine: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

private extension ListeningStats.Period {
    var title: String {
        switch self {
        case .week: NSLocalizedString("Week", comment: "Stats: period")
        case .month: NSLocalizedString("Month", comment: "Stats: period")
        case .year: NSLocalizedString("Year", comment: "Stats: period")
        }
    }

    var barWidth: CGFloat {
        switch self {
        case .week: 22
        case .month: 24
        case .year: 16
        }
    }

    /// Under the bar: "M", "7–13", "D". In short, a week is the day it starts on: "7".
    func label(of bar: ListeningStats.Bar, isShort: Bool) -> String {
        let start = bar.interval.start
        switch self {
        case .week: return start.formatted(.dateTime.weekday(.narrow))
        case .month:
            let days = [start, bar.lastDay].map { $0.formatted(.dateTime.day()) }
            return isShort || days[0] == days[1] ? days[0] : days.joined(separator: "–")
        case .year: return start.formatted(.dateTime.month(.narrow))
        }
    }

    /// In full, for VoiceOver and once the bar is chosen: "Monday", "December 7 – 13", "December".
    func name(of bar: ListeningStats.Bar) -> String {
        let start = bar.interval.start
        let name = switch self {
        case .week: start.formatted(.dateTime.weekday(.wide))
        case .month: (start..<bar.lastDay.addingTimeInterval(1)).formatted(.interval.day().month(.wide))
        case .year: start.formatted(.dateTime.month(.wide))
        }
        return name.prefix(1).localizedCapitalized + name.dropFirst()
    }
}

private extension ListeningStats.Bar {
    /// Noon would do as well: only its day is shown.
    var lastDay: Date { interval.end.addingTimeInterval(-60) }
}
