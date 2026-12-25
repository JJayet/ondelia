import LibraryModels
import SwiftUI

/// The player's scrubber: two lines of time — the book's, the chapter's — over a line that
/// seeks when it is dragged. The bar spans the chapter or the whole book; tapping the times
/// switches, and the line the bar is following reads brighter than the other.
///
/// It reads the playback position itself, so that the screen around it does not have to.
struct ChapterScrubber: View {
    let chapters: [ChapterModel]
    private let audioManager = GlobalAudioManager.shared

    /// Whether the bar spans the book. Off — the chapter — by default: a twelve-hour bar never
    /// visibly moves.
    @AppStorage(GlobalAudioManager.scrubsBookKey) private var scrubsBook = false

    var height: CGFloat = 6
    /// The phone's player: the bar with its knob, and under it the one time left, at the speed chosen.
    var showsOnlyTimeLeft = false
    /// Touchable height. The line itself is hairline-thin; a finger is not.
    private let touchHeight: CGFloat = 30

    /// Where the finger is, while it is down. The bar and the labels follow this instead of
    /// playback, so a drag is something you can see before you commit to it.
    @State private var dragFraction: Double?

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
    private var showsChapterLine: Bool { !chapters.isEmpty }

    var body: some View {
        VStack(spacing: 10) {
            if !showsOnlyTimeLeft { timesButton }
            bar
            if showsOnlyTimeLeft {
                Text(TimeInterval.timeLeftLabel((max(range.upperBound - shownPosition, 0) / max(rate, 0.1)).clockFormatted))
                    .scaledFont(13.5, weight: .medium)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 2)
            }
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
                in: 0...1
            )
                .accessibilityLabel(NSLocalizedString("Playback position", comment: "Player progress slider label"))
                .accessibilityValue(Text(spokenPosition))
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.progressSlider)
        }
    }

    private var timesButton: some View {
        Button {
            withHapticFeedback { scrubsBook.toggle() }
        } label: {
            VStack(spacing: 4) {
                timeLine(
                    shownPosition.clockFormatted,
                    String(
                        format: NSLocalizedString("%@ left in the book", comment: "Player: time left in the book"),
                        max(duration - shownPosition, 0).clockFormatted
                    ),
                    active: scrubsBook || !showsChapterLine
                )
                // Follows the finger across chapters when the bar spans the book.
                if showsChapterLine, let chapter = chapterRange(at: shownPosition) {
                    timeLine(
                        String(
                            format: NSLocalizedString(
                                "%@ into the chapter",
                                comment: "Player: elapsed time within the current chapter"
                            ),
                            max(shownPosition - chapter.lowerBound, 0).clockFormatted
                        ),
                        String(
                            format: NSLocalizedString("%@ left", comment: "Player: time left in the chapter"),
                            max(chapter.upperBound - shownPosition, 0).clockFormatted
                        ),
                        active: !scrubsBook
                    )
                }
            }
            .scaledFont(12)
            .monospacedDigit()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(chapters.isEmpty)
        // The lock screen bar follows the same choice.
        .onChange(of: scrubsBook) { audioManager.updateNowPlayingInfo() }
        .accessibilityLabel(NSLocalizedString("Progress bar spans", comment: "Player: what the scrubber covers"))
        .accessibilityValue(
            scrubsBook
                ? NSLocalizedString("The book", comment: "Player: scrubber spans the book")
                : NSLocalizedString("The chapter", comment: "Player: scrubber spans the chapter")
        )
    }

    private var bar: some View {
        GeometryReader { geometry in
            ProgressLine(value: shownFraction, height: height)
                .overlay(alignment: .leading) {
                    if showsOnlyTimeLeft {
                        Circle()
                            .fill(.white)
                            .shadow(color: .black.opacity(0.45), radius: 2.5, y: 1)
                            .frame(width: 16, height: 16)
                            .offset(x: geometry.size.width * shownFraction - 8)
                    }
                }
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

    /// "12 minutes, 4 seconds elapsed, 31 minutes left", of what the bar spans.
    private var spokenPosition: String {
        let elapsed = shownFraction * span
        return String(
            format: NSLocalizedString("%@ elapsed, %@ left", comment: "Player: spoken position, two durations such as 5 minutes, 12 seconds"),
            Self.spoken(elapsed),
            Self.spoken(span - elapsed)
        )
    }

    private static func spoken(_ time: TimeInterval) -> String {
        Duration.seconds(time.rounded()).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 2)
        )
    }

    private func ratio(at x: CGFloat, in width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return min(max(Double(x / width), 0), 1)
    }

    @ViewBuilder
    private func timeLine(_ leading: String, _ trailing: String, active: Bool) -> some View {
        HStack(spacing: 8) {
            Text(leading)
            Spacer(minLength: 0)
            Text(trailing)
        }
        .foregroundStyle(active ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
    }
}
