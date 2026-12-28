import Foundation
import LibraryModels

// MARK: - The chart on top of the Stats screen
extension ListeningStats {
    /// What the chart covers, and what one bar of it is: a day, a week, a month.
    enum Period: CaseIterable {
        case week, month, year

        var span: Calendar.Component {
            switch self {
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            }
        }

        var bar: Calendar.Component {
            switch self {
            case .week: .day
            case .month: .weekOfYear
            case .year: .month
            }
        }
    }

    struct Bar: Identifiable, Equatable {
        /// The days it covers: a week that starts or ends outside the month is cut to it.
        let interval: DateInterval
        let seconds: TimeInterval
        var id: Date { interval.start }
    }

    /// The bars of the week, month or year `now` is in, the ones still to come included.
    func bars(for period: Period) -> [Bar] {
        guard let span = calendar.dateInterval(of: period.span, for: now) else { return [] }
        let inside = sessions.filter { span.start <= $0.startedAt && $0.startedAt < span.end }
        var bars: [Bar] = []
        var start = span.start
        while start < span.end, let whole = calendar.dateInterval(of: period.bar, for: start), whole.end > start {
            let interval = DateInterval(start: start, end: min(whole.end, span.end))
            // Half open, unlike `DateInterval.contains`: midnight belongs to one day only.
            let seconds = inside
                .filter { $0.startedAt >= interval.start && $0.startedAt < interval.end }
                .reduce(0) { $0 + $1.seconds }
            bars.append(Bar(interval: interval, seconds: seconds))
            start = whole.end
        }
        return bars
    }

    var today: TimeInterval { seconds(inThe: .day) }

    /// This year's hours over its months so far, from the first one with any listening: someone
    /// who started in November is not told about ten empty months.
    var monthlyAverage: TimeInterval {
        let months = bars(for: .year).filter { $0.interval.start <= now }.drop { $0.seconds == 0 }
        guard !months.isEmpty else { return 0 }
        return months.reduce(0) { $0 + $1.seconds } / Double(months.count)
    }

    /// What a week has to hold for the month to reach `goal`.
    func weeklyPace(for goal: TimeInterval) -> TimeInterval {
        guard let days = calendar.range(of: .day, in: .month, for: now)?.count, days > 0 else { return 0 }
        return goal * 7 / Double(days)
    }

    /// The years with something in the log, the latest first.
    var years: [Int] { Set(sessions.map { calendar.component(.year, from: $0.startedAt) }).sorted(by: >) }

    /// The same numbers, from that year's sessions only.
    func only(year: Int) -> ListeningStats {
        ListeningStats(
            sessions.filter { calendar.component(.year, from: $0.startedAt) == year }, now: now, calendar: calendar
        )
    }
}
