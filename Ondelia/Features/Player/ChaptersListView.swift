import SwiftUI

/// One chapter as the list shows it: a plain value, read from the model once.
///
/// Rows built on `ChapterModel` read SwiftData on every pass, and the player's sheet was
/// rebuilt on each 4 Hz playback tick, so the list re-read every visible chapter while it
/// was being scrolled.
struct ChapterListItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let number: Int
    let title: String?
    let startTime: TimeInterval
    let endTime: TimeInterval

    init(id: UUID, number: Int, title: String?, startTime: TimeInterval, endTime: TimeInterval) {
        self.id = id
        self.number = number
        self.title = title
        self.startTime = startTime
        self.endTime = endTime
    }

    init(_ chapter: ChapterModel) {
        self.init(
            id: chapter.id,
            number: Int(chapter.chapterNumber),
            title: chapter.title,
            startTime: chapter.startTime,
            endTime: chapter.endTime
        )
    }
}

extension [ChapterListItem] {
    /// The chapter around `time`, else the last one that started before it: the same rule as
    /// the player's title, so both name the same chapter. Expects start order.
    func current(at time: TimeInterval) -> ChapterListItem? {
        first { time >= $0.startTime && time < $0.endTime } ?? last { time >= $0.startTime }
    }
}

/// The chapters of an audiobook, the one being heard marked and scrolled to when the sheet opens.
///
/// Equatable on the audiobook, and presented with `.equatable()`: the player's body runs on
/// every playback tick, and without it each tick rebuilt this sheet under the listener's finger.
struct ChapterListView: View, Equatable {
    let audiobook: AudiobookModel
    /// The audiobook's id, held as a value so `==` can read it off the main actor.
    private let audiobookID: UUID
    let onChapterTap: (ChapterListItem) -> Void
    @Environment(\.dismiss) private var dismiss

    init(audiobook: AudiobookModel, onChapterTap: @escaping (ChapterListItem) -> Void) {
        self.audiobook = audiobook
        self.audiobookID = audiobook.id
        self.onChapterTap = onChapterTap
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID
    }

    var body: some View {
        // Read here, so Observation rebuilds the list when the chapters themselves change.
        let items = audiobook.sortedChapters.map { ChapterListItem($0) }
        NavigationStack {
            ChapterListClock(audiobook: audiobook, items: items, onTap: onChapterTap)
                .background(TintedBackground(intensity: 0.55))
                .navigationTitle(NSLocalizedString("Chapters", comment: "Chapter list sheet title"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(NSLocalizedString("Done", comment: "Done button")) { withHapticFeedback { dismiss() } }
                    }
                }
        }
    }
}

/// The only layer that watches the clock. It turns the playback position into a chapter id,
/// and the rows below only rebuild when that id changes.
private struct ChapterListClock: View {
    let audiobook: AudiobookModel
    let items: [ChapterListItem]
    let onTap: (ChapterListItem) -> Void
    private let audio = GlobalAudioManager.shared

    /// The list can show an audiobook other than the one loaded, from its detail screen.
    private var isLoaded: Bool { audio.currentAudiobook?.id == audiobook.id && audio.player != nil }

    var body: some View {
        let time = isLoaded ? audio.getCurrentTime() : audiobook.currentPosition
        ChapterRows(
            items: items,
            currentID: items.current(at: time)?.id,
            isPlaying: isLoaded && audio.playbackState == .playing,
            onTap: onTap
        )
        .equatable()
    }
}

/// A `List`, not a `LazyVStack`: the collection view underneath reuses its rows and can open
/// on any chapter without laying out the hundreds before it.
private struct ChapterRows: View, Equatable {
    let items: [ChapterListItem]
    let currentID: ChapterListItem.ID?
    let isPlaying: Bool
    let onTap: (ChapterListItem) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.currentID == rhs.currentID && lhs.isPlaying == rhs.isPlaying && lhs.items == rhs.items
    }

    var body: some View {
        ScrollViewReader { proxy in
            List(items) { item in
                ChapterRowView(chapter: item, isCurrent: item.id == currentID, isPlaying: isPlaying) {
                    onTap(item)
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
                .id(item.id)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.vertical, 8, for: .scrollContent)
            .onAppear {
                guard let currentID else { return }
                proxy.scrollTo(currentID, anchor: .center)
            }
        }
    }
}

struct ChapterRowView: View {
    let chapter: ChapterListItem
    var isCurrent = false
    /// False rests the playing mark: playback is paused, or this audiobook is not the one loaded.
    var isPlaying = false
    let onTap: () -> Void

    private var title: String {
        chapter.title
            ?? String(
                format: NSLocalizedString("Chapter %d", comment: "Default chapter title with number"),
                chapter.number
            )
    }

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            HStack(spacing: 13) {
                // The playing chapter trades its number for the design's three-bar meter.
                Group {
                    if isCurrent {
                        PlayingBars(animated: isPlaying)
                    } else {
                        Text(verbatim: "\(chapter.number)")
                            .font(.system(size: 12.5))
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 26)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text(chapter.startTime.clockFormatted)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 0)
            }
            .padding(.vertical, 13)
            .padding(.horizontal, 12)
            .background {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
