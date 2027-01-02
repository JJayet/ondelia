import LibraryModels
import SwiftUI

/// A chapter in the list: its number, its name and how long it is.
struct ChapterRowView: View {
    let chapter: ChapterListItem
    var isCurrent = false
    /// False rests the playing mark: playback is paused, or this audiobook is not the one loaded.
    var isPlaying = false
    /// How far from here the mark was before this chapter became the current one.
    var markGlide: CGFloat = 0
    let onTap: () -> Void
    /// The column of the numbers, as wide for 9 as for 120.
    @ScaledMetric(relativeTo: .footnote) private var numberWidth: CGFloat = 28
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    // The name has the whole width, and the numbers a line over it.
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 12) {
                            number
                            length
                        }
                        name(lines: 4)
                    }
                    .padding(.vertical, 8)
                } else {
                    HStack(spacing: 12) {
                        number.frame(width: numberWidth, alignment: .leading)
                        name(lines: dynamicTypeSize > .xLarge ? 2 : 1)
                        length
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 54)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.primary.opacity(isCurrent ? 0.1 : 0))
                    .nudges(from: CGSize(width: 0, height: isCurrent ? markGlide : 0), trigger: isCurrent)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    /// The playing chapter trades its number for the design's three-bar meter.
    @ViewBuilder
    private var number: some View {
        if isCurrent {
            PlayingBars(animated: isPlaying)
        } else {
            Text(verbatim: "\(chapter.number)")
                .scaledFont(13, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(Color.quietText)
                .lineLimit(1)
        }
    }

    private func name(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(chapter.displayTitle)
                .scaledFont(15.5, weight: .semibold)
                .foregroundStyle(nameColor)
                .lineLimit(lines)
                .truncationMode(.middle)
            if let creditsLine {
                Text(creditsLine)
                    .scaledFont(12.5)
                    .foregroundStyle(Color.quietText)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var length: some View {
        let time = max(chapter.endTime - chapter.startTime, 0)
        return Text(time.clockFormatted)
            .scaledFont(13)
            .monospacedDigit()
            .foregroundStyle(Color.quietText)
            .accessibilityLabel(time.spelledOut)
    }

    /// Credits read as set aside, whether or not playback skips them.
    private var nameColor: Color {
        isCurrent ? .chosenAccent : chapter.credits == nil ? .primary : .quietText
    }

    /// Unless the chapter's own name says it already.
    private var creditsLine: String? {
        guard let title = chapter.credits?.title,
              chapter.displayTitle.localizedCaseInsensitiveCompare(title) != .orderedSame else { return nil }
        return title
    }
}

/// Three bars breathing at different rates — the "this one is playing" mark in the design.
struct PlayingBars: View {
    /// False rests the bars: playback is paused.
    var animated = true
    @State private var animating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let heights: [(CGFloat, CGFloat, Double)] = [(4, 13, 0), (11, 5, 0.15), (7, 14, 0.3)]

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, bar in
                Capsule()
                    .fill(.tint)
                    .frame(width: 2.5, height: animating ? bar.1 : bar.0)
                    .animation(
                        reduceMotion || !animated
                            ? nil
                            : .easeInOut(duration: 0.45).repeatForever(autoreverses: true).delay(bar.2),
                        value: animating
                    )
            }
        }
        .frame(height: 14, alignment: .bottom)
        .onChange(of: animated, initial: true) { _, animated in animating = animated }
        .accessibilityHidden(true)
    }
}
