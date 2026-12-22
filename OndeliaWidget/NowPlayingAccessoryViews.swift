import SwiftUI
import WidgetKit

/// The audiobook on the Lock Screen: how far through it is and what is left of it.
struct AccessoryNowPlayingView: View {
    let entry: NowPlayingEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryRectangular: rectangular
        default: circular
        }
    }

    private var progress: Double { entry.audiobook.map { Double($0.progress) } ?? 0 }

    /// "3h 20m left", or that nothing has been played.
    private var left: String {
        guard entry.audiobook != nil else { return String(localized: "Nothing playing") }
        return String(localized: "\(max(entry.duration - entry.currentTime, 0).hoursMinutesFormatted) left")
    }

    private var circular: some View {
        Gauge(value: progress) {
            Image(systemName: "book.closed")
        } currentValueLabel: {
            if entry.audiobook == nil {
                Image(systemName: "book.closed")
            } else {
                Text(progress, format: .percent.precision(.fractionLength(0)))
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.audiobook?.title ?? left)
        .accessibilityValue(entry.audiobook == nil ? Text(verbatim: "") : Text(left))
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let audiobook = entry.audiobook {
                Text(audiobook.title)
                    .font(.headline)
                    .lineLimit(1)
                    .widgetAccentable()
                Text(left)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Gauge(value: progress) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
                    .accessibilityHidden(true)
            } else {
                Label(left, systemImage: "book.closed").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var inline: some View {
        if let audiobook = entry.audiobook {
            Text(verbatim: "\(left) · \(audiobook.title)")
        } else {
            Label(left, systemImage: "book.closed")
        }
    }
}
