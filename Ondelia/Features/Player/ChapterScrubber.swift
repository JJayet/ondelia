import LibraryModels
import SwiftUI

/// The player's scrubber: two lines of time — the book's, the chapter's — over a line that
/// seeks when it is dragged. The bar spans the chapter or the whole book; tapping the times
/// switches, and the line the bar is following reads brighter than the other.
struct ChapterScrubber: View {
    /// Position in the book.
    let position: TimeInterval
    let duration: TimeInterval
    let chapters: [ChapterModel]
    let onSeek: (TimeInterval) -> Void

    static let showChapterTimesKey = "player.showChapterTimes"
    /// Settings > Progress Bar: whether the chapter line shows at all.
    @AppStorage(ChapterScrubber.showChapterTimesKey) private var showsChapterTimes = true
    /// Whether the bar spans the book. Off — the chapter — by default: a twelve-hour bar never
    /// visibly moves.
    @AppStorage(GlobalAudioManager.scrubsBookKey) private var scrubsBook = false

    var height: CGFloat = 6
    /// Touchable height. The line itself is hairline-thin; a finger is not.
    private let touchHeight: CGFloat = 30

    /// Where the finger is, while it is down. The bar and the labels follow this instead of
    /// playback, so a drag is something you can see before you commit to it.
    /// Gesture state, so it also clears when the system takes the drag away.
    @GestureState private var dragFraction: Double?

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
    private var showsChapterLine: Bool { showsChapterTimes && !chapters.isEmpty }

    var body: some View {
        VStack(spacing: 10) {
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
            .onChange(of: scrubsBook) { GlobalAudioManager.shared.updateNowPlayingInfo() }
            .accessibilityLabel(NSLocalizedString("Progress bar spans", comment: "Player: what the scrubber covers"))
            .accessibilityValue(
                scrubsBook
                    ? NSLocalizedString("The book", comment: "Player: scrubber spans the book")
                    : NSLocalizedString("The chapter", comment: "Player: scrubber spans the chapter")
            )

            GeometryReader { geometry in
                ProgressLine(value: shownFraction, height: height)
                    .frame(height: touchHeight, alignment: .center)
                    .contentShape(Rectangle())
                    // A tap is not a seek: the bar is too easy to brush on the way to the
                    // buttons under it. The finger has to travel first.
                    .gesture(
                        DragGesture(minimumDistance: 8)
                            .updating($dragFraction) { value, fraction, _ in
                                fraction = ratio(at: value.location.x, in: geometry.size.width)
                            }
                            .onEnded { value in
                                let target = ratio(at: value.location.x, in: geometry.size.width)
                                withHapticFeedback { onSeek(range.lowerBound + target * span) }
                            }
                    )
            }
            .frame(height: touchHeight)
            // The bar grew to fit a finger; the layout keeps the spacing it had.
            .padding(.vertical, -(touchHeight - height) / 2)
        }
        // VoiceOver — and the UI suite — reach this as the playback slider it stands in for.
        // The value has to be spelled out: a `Slider` inside a representation reports none of
        // its own.
        .accessibilityRepresentation {
            Slider(
                value: Binding(
                    get: { shownFraction },
                    set: { fraction in
                        withHapticFeedback { onSeek(range.lowerBound + fraction * span) }
                    }
                ),
                in: 0...1
            )
                .accessibilityLabel(NSLocalizedString("Playback position", comment: "Player progress slider label"))
                .accessibilityValue(Text(spokenPosition))
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.progressSlider)
        }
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
