//
//  IsoraWatchWidgetViews.swift
//  IsoraWatchWidget
//

import SwiftUI
import NowPlayingShared
import WidgetKit
import UIKit

/// UI strings, centralized so a later localization pass only touches this file.
enum WidgetStrings {
    static let configurationDisplayName = "Ondelia"
    static let configurationDescription = String(localized: "Resume what you're currently listening to.")
    static let emptyState = String(localized: "No book")
    static let chapterAbbreviation = String(localized: "ch.")
    static let separator = " · "
}

struct WatchNowPlayingWidgetView: View {
    let entry: WatchNowPlayingEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if entry.snapshot.title == nil {
            EmptyStateView(family: family)
        } else {
            switch family {
            case .accessoryCircular:
                CircularNowPlayingView(snapshot: entry.snapshot)
            case .accessoryRectangular:
                RectangularNowPlayingView(snapshot: entry.snapshot)
            case .accessoryCorner:
                CornerNowPlayingView(snapshot: entry.snapshot)
            case .accessoryInline:
                InlineNowPlayingView(snapshot: entry.snapshot)
            default:
                RectangularNowPlayingView(snapshot: entry.snapshot)
            }
        }
    }
}

private struct EmptyStateView: View {
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(WidgetStrings.emptyState, systemImage: "waveform")
        case .accessoryCorner:
            Image(systemName: "waveform")
                .widgetLabel(WidgetStrings.emptyState)
        default:
            VStack(spacing: 2) {
                Image(systemName: "waveform")
                    .font(.title3)
                Text(WidgetStrings.emptyState)
                    .font(.caption2)
            }
            .foregroundStyle(.secondary)
        }
    }
}

private struct CircularNowPlayingView: View {
    let snapshot: NowPlayingSnapshot

    var body: some View {
        Gauge(value: Double(snapshot.progressPercent), in: 0...100) {
            // What it is a part of.
            if let chapter = snapshot.measuredChapter {
                Text(verbatim: "\(WidgetStrings.chapterAbbreviation) \(chapter.number)").minimumScaleFactor(0.8)
            } else {
                Image(systemName: "waveform")
            }
        } currentValueLabel: {
            Text(snapshot.percentText)
                .font(.system(.title3, design: .rounded).bold())
                .minimumScaleFactor(0.6)
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
        .reads(snapshot)
    }
}

private struct RectangularNowPlayingView: View {
    let snapshot: NowPlayingSnapshot

    var body: some View {
        HStack(spacing: 6) {
            coverView
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.title ?? "")
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Gauge(value: Double(snapshot.progressPercent), in: 0...100) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryLinear)
                .widgetAccentable()
            }
        }
        .reads(snapshot, and: String(
            format: NSLocalizedString("%@ left", comment: "Remaining listening time"), snapshot.remainingInBook.spelledOut
        ))
    }

    @ViewBuilder
    private var coverView: some View {
        if let data = snapshot.cover, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                // On a tinted face, its colours would all become one.
                .widgetAccentedRenderingMode(.desaturated)
                .aspectRatio(contentMode: .fill)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
                .frame(width: 40, height: 40)
                .overlay { Image(systemName: "book.closed") }
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if let number = snapshot.chapter?.number {
            parts.append("\(WidgetStrings.chapterAbbreviation) \(number)")
        }
        parts.append(snapshot.remainingInBook.hoursMinutesFormatted)
        return parts.joined(separator: WidgetStrings.separator)
    }
}

private struct CornerNowPlayingView: View {
    let snapshot: NowPlayingSnapshot

    var body: some View {
        // What a tap does; while it plays, that it does.
        Image(systemName: snapshot.isPlaying ? "waveform" : "play.fill")
            .widgetLabel {
                Gauge(value: Double(snapshot.progressPercent), in: 0...100) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryLinearCapacity)
                .widgetAccentable()
            }
            .reads(snapshot)
    }
}

private struct InlineNowPlayingView: View {
    let snapshot: NowPlayingSnapshot

    var body: some View {
        let chapter = snapshot.measuredChapter.map { "\(WidgetStrings.chapterAbbreviation) \($0.number)" }
        let parts = [WidgetStrings.configurationDisplayName, chapter, snapshot.percentText]
            .compactMap { $0 }
        Text(parts.joined(separator: WidgetStrings.separator))
    }
}

private extension NowPlayingSnapshot {
    /// "45%", or "45 %" in French.
    var percentText: String { (Double(progressPercent) / 100).formatted(.percent.precision(.fractionLength(0))) }
}

private extension View {
    /// For VoiceOver: a gauge alone says a number, and not of what.
    func reads(_ snapshot: NowPlayingSnapshot, and detail: String? = nil) -> some View {
        let chapter = snapshot.measuredChapter.map {
            String(format: NSLocalizedString("Chapter %d", comment: "Chapter number"), $0.number)
        }
        return accessibilityElement(children: .ignore)
            .accessibilityLabel(snapshot.title ?? "")
            .accessibilityValue([chapter, snapshot.percentText, detail].compactMap { $0 }.joined(separator: ", "))
    }
}
