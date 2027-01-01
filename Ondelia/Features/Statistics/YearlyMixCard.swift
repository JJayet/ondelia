import SwiftUI

/// The year, month by month: which books took the hours. Books share the row in proportion.
struct YearlyMixCard: View {
    let months: [ListeningStats.MonthMix]
    /// The same for every month, so that the bars compare.
    @ScaledMetric(relativeTo: .caption2) private var nameWidth: CGFloat = 42
    @ScaledMetric(relativeTo: .footnote) private var timeWidth: CGFloat = 60
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    /// As many books as a month shows by name.
    private static let named = 3

    var body: some View {
        let peak = months.map(\.total).max() ?? 0
        StatCard(symbol: "chart.bar", title: NSLocalizedString("Yearly Book Mix", comment: "Statistics card")) {
            EmptyView()
        } content: {
            if months.isEmpty {
                Text(NSLocalizedString("Nothing yet", comment: "Statistics: empty list"))
                    .scaledFont(13).foregroundStyle(Color.quietText)
            }
            ForEach(months) { month in
                Group {
                    if dynamicTypeSize.isAccessibilitySize { stacked(month, peak: peak) } else { line(month, peak: peak) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func line(_ month: ListeningStats.MonthMix, peak: TimeInterval) -> some View {
        HStack(spacing: 10) {
            name(month).frame(width: nameWidth, alignment: .leading)
            bar(month, peak: peak, showsTitles: true)
            time(month).frame(width: timeWidth, alignment: .trailing)
        }
    }

    /// Large titles do not fit in the bar: they go under it.
    private func stacked(_ month: ListeningStats.MonthMix, peak: TimeInterval) -> some View {
        let rest = month.books.count - Self.named
        let titles = month.books.prefix(Self.named).map(\.title) + (rest > 0 ? ["+\(rest)"] : [])
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                name(month)
                Spacer()
                time(month)
            }
            bar(month, peak: peak, showsTitles: false)
            Text(titles.joined(separator: " · ")).scaledFont(11, weight: .medium)
        }
    }

    private func name(_ month: ListeningStats.MonthMix) -> some View {
        Text(month.month.formatted(.dateTime.month(.abbreviated)).uppercased())
            .scaledFont(11, weight: .semibold)
            .tracking(0.8)
            .foregroundStyle(Color.quietText)
    }

    private func time(_ month: ListeningStats.MonthMix) -> some View {
        Text(month.total.hoursMinutesFormatted).scaledFont(13, weight: .semibold).lineLimit(1)
    }

    /// Up to three books as tinted segments sized by their share of the month; the rest as +N.
    private func bar(_ month: ListeningStats.MonthMix, peak: TimeInterval, showsTitles: Bool) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width * (peak > 0 ? month.total / peak : 0)
            let shown = month.books.prefix(Self.named)
            let rest = month.books.count - shown.count
            HStack(spacing: 3) {
                ForEach(Array(shown.enumerated()), id: \.offset) { index, book in
                    Text(showsTitles ? book.title : "")
                        .scaledFont(11, weight: .medium)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .frame(width: max(width * book.seconds / max(month.total, 1) - (rest > 0 ? 10 : 0), 8), height: 26)
                        .background(Color.chosenAccent.opacity(1 - 0.2 * Double(index)), in: Capsule())
                        .foregroundStyle(ink(on: index))
                }
                if rest > 0 {
                    Text(verbatim: showsTitles ? "+\(rest)" : "")
                        .scaledFont(11, weight: .semibold)
                        .frame(width: 30, height: 26)
                        .background(.quaternary, in: Capsule())
                }
            }
        }
        .frame(height: 26)
    }

    /// White is lost on the paler segments of a light page.
    private func ink(on index: Int) -> Color { index > 0 && colorScheme == .light ? .black : .onAccent }
}
