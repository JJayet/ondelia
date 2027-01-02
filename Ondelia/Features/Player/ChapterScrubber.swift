import LibraryModels
import SwiftUI

/// The player's scrubber: a line that seeks when it is dragged, and under it the time left at the
/// speed chosen. It spans the chapter, or the whole book for whoever asked for that in Settings.
///
/// It reads the playback position itself, so that the screen around it does not have to.
struct ChapterScrubber: View {
    let chapters: [ChapterModel]
    private let audioManager = GlobalAudioManager.shared

    /// Whether the bar spans the book. Off — the chapter — by default: a twelve-hour bar never
    /// visibly moves.
    @AppStorage(GlobalAudioManager.scrubsBookKey) private var scrubsBook = false

    private let height: CGFloat = 6
    /// Touchable height. The line itself is hairline-thin; a finger is not.
    private let touchHeight: CGFloat = 30

    /// Where the finger is, while it is down. The bar and the labels follow this instead of
    /// playback, so a drag is something you can see before you commit to it.
    @State private var dragFraction: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Position in the book.
    private var position: TimeInterval { audioManager.getCurrentTime() }
    private var duration: TimeInterval { audioManager.getDuration() }
    private var rate: Double { Double(audioManager.getPlaybackRate()) }

    /// The span of the chapter around `time`, or nil when the book has none there.
    private func chapterRange(at time: TimeInterval) -> ClosedRange<TimeInterval>? {
        chapters.span(at: time)
    }

    /// What the bar spans. Pinned to playback, not the finger, so it holds still during a drag.
    private var range: ClosedRange<TimeInterval> {
        (scrubsBook ? nil : chapterRange(at: position)) ?? 0...max(duration, 1)
    }
    private var span: TimeInterval { max(range.upperBound - range.lowerBound, 1) }
    private var playedFraction: Double {
        min(max((position - range.lowerBound) / span, 0), 1)
    }
    /// What the bar shows: the finger while dragging, playback otherwise.
    private var shownFraction: Double { dragFraction ?? playedFraction }
    /// Position in the book the bar shows.
    private var shownPosition: TimeInterval { range.lowerBound + shownFraction * span }

    var body: some View {
        VStack(spacing: 10) {
            bar
            Text(TimeInterval.timeLeftLabel((max(range.upperBound - shownPosition, 0) / max(rate, 0.1)).clockFormatted))
                .scaledFont(13.5, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(Color.quietText)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 2)
        }
        // VoiceOver — and the UI suite — reach this as the playback slider it stands in for.
        // The value has to be spelled out: a `Slider` inside a representation reports none of
        // its own.
        .accessibilityRepresentation {
            Slider(
                value: Binding(
                    get: { shownFraction },
                    set: { fraction in
                        withHapticFeedback { audioManager.seek(to: range.lowerBound + fraction * span) }
                    }
                ),
                in: 0...1,
                step: Self.step(over: span)
            )
                .accessibilityLabel(NSLocalizedString("Playback position", comment: "Player progress slider label"))
                .accessibilityValue(Text(spokenPosition))
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.progressSlider)
        }
    }

    private var bar: some View {
        GeometryReader { geometry in
            line(in: geometry.size.width)
                .frame(height: touchHeight, alignment: .center)
                .contentShape(Rectangle())
                // A tap is not a seek: the bar is too easy to brush on the way to the
                // buttons under it. The finger has to travel first, and sideways: down is the
                // swipe that closes the player.
                .gesture(SidewaysPanGesture { x in
                    dragFraction = ratio(at: x, in: geometry.size.width)
                } onEnded: { x in
                    dragFraction = nil
                    guard let x else { return }
                    let target = ratio(at: x, in: geometry.size.width)
                    withHapticFeedback { audioManager.seek(to: range.lowerBound + target * span) }
                })
        }
        .frame(height: touchHeight)
        // The bar grew to fit a finger; the layout keeps the spacing it had.
        .padding(.vertical, -(touchHeight - height) / 2)
    }

    private func line(in width: CGFloat) -> some View {
        ProgressLine(value: shownFraction, height: height)
            .overlay(alignment: .leading) {
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.45), radius: 2.5, y: 1)
                    .frame(width: 16, height: 16)
                    .offset(x: width * shownFraction - 8)
            }
            // A jump glides; playback moves it a hair at a time, which needs no animation.
            .animation(reduceMotion || dragFraction != nil ? nil : .easeOut(duration: 0.34), value: audioManager.jumps)
    }

    /// "12 minutes, 4 seconds elapsed, 31 minutes left", of what the bar spans.
    private var spokenPosition: String {
        let elapsed = shownFraction * span
        return String(
            format: NSLocalizedString("%@ elapsed, %@ left", comment: "Player: spoken position, two durations such as 5 minutes, 12 seconds"),
            elapsed.spelledOut,
            (span - elapsed).spelledOut
        )
    }

    /// What one swipe of VoiceOver moves by, as a share of the bar: half a minute, or five over a whole audiobook.
    /// Never more than a tenth, which a swipe is by default: it would cross a short chapter.
    static func step(over span: TimeInterval) -> Double {
        min((span > 2 * 3600 ? 300 : 30) / max(span, 1), 0.1)
    }

    private func ratio(at x: CGFloat, in width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return min(max(Double(x / width), 0), 1)
    }
}
