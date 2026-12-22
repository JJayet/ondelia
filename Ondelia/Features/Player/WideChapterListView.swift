import SwiftUI

/// The chapters of the audiobook the player shows, as the table of the wide layouts (iPad, Mac,
/// iPhone Duo).
///
/// Equatable on the audiobook, and used with `.equatable()`: the player's body runs on every
/// playback tick, and each one used to rebuild every row.
struct WideChapterListView: View, Equatable {
    let audiobook: AudiobookModel
    /// The audiobook's id, held as a value so `==` can read it off the main actor.
    private let audiobookID: UUID

    init(audiobook: AudiobookModel) {
        self.audiobook = audiobook
        self.audiobookID = audiobook.id
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID
    }

    var body: some View {
        // Read here, so Observation rebuilds the table when the chapters themselves change.
        WideChapterClock(audiobook: audiobook, items: audiobook.sortedChapters.map { ChapterListItem($0) })
    }
}

/// Turns the playback position into a chapter; the rows below only rebuild when that changes.
private struct WideChapterClock: View {
    let audiobook: AudiobookModel
    let items: [ChapterListItem]
    private let audio = GlobalAudioManager.shared

    var body: some View {
        let position = audio.position(in: audiobook)
        WideChapterRows(
            items: items,
            currentID: items.current(at: position)?.id,
            isPlaying: audio.currentAudiobook?.id == audiobook.id && audio.playbackState == .playing,
            audiobook: audiobook
        )
        .equatable()
    }
}

private struct WideChapterRows: View, Equatable {
    let items: [ChapterListItem]
    let currentID: ChapterListItem.ID?
    let isPlaying: Bool
    let audiobook: AudiobookModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.currentID == rhs.currentID && lhs.isPlaying == rhs.isPlaying && lhs.items == rhs.items
    }

    var body: some View {
        let current = items.firstIndex { $0.id == currentID }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(NSLocalizedString("Chapters", comment: "Chapter list sheet title"))
                    .font(.system(size: 20, weight: .bold))
                Text(String(
                    format: NSLocalizedString("%d listened · %d left", comment: "Player: chapters heard and remaining"),
                    current ?? 0,
                    items.count - (current ?? 0)
                ))
                .font(.system(size: 13.5))
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)

            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy: `scrollTo` needs the target row to exist, and a book has at
                    // most a few hundred chapters.
                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            Group {
                                if index == current {
                                    CurrentWideChapterRow(chapter: item, isPlaying: isPlaying, audiobook: audiobook) {
                                        play(item)
                                    }
                                } else {
                                    WideChapterRow(
                                        chapter: item,
                                        state: index < (current ?? 0) ? .heard : .upcoming,
                                        isPlaying: isPlaying
                                    ) { play(item) }
                                }
                            }
                            .id(item.id)
                        }
                    }
                }
                // On change, not on appear: the position is still 0 when the screen opens,
                // so "current" is chapter 1 until the engine has loaded the book. This also
                // keeps the playing chapter in view as the book moves on.
                .onChange(of: currentID, initial: true) { _, id in
                    guard let id else { return }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(80))
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }
            .glassCard(cornerRadius: 20)
        }
        .frame(maxHeight: .infinity)
    }

    private func play(_ chapter: ChapterListItem) {
        GlobalAudioManager.shared.seek(to: chapter.startTime)
        GlobalAudioManager.shared.resumePlayback()
    }
}

/// The one row that follows the clock: the time left in the chapter, and its hairline.
private struct CurrentWideChapterRow: View {
    let chapter: ChapterListItem
    let isPlaying: Bool
    let audiobook: AudiobookModel
    let onTap: () -> Void

    var body: some View {
        WideChapterRow(
            chapter: chapter,
            state: .inProgress(chapter, at: GlobalAudioManager.shared.position(in: audiobook)),
            isPlaying: isPlaying,
            onTap: onTap
        )
    }
}

/// One line of the wide chapter table: number or playing bars, title, "listened" or the
/// time left, the chapter's length; the playing row carries a hairline of its own progress.
struct WideChapterRow: View {
    enum State {
        case heard
        case current(remaining: TimeInterval, fraction: Double)
        case upcoming

        static func inProgress(_ chapter: ChapterListItem, at position: TimeInterval) -> Self {
            .current(
                remaining: max(chapter.endTime - position, 0),
                fraction: (position - chapter.startTime) / max(chapter.endTime - chapter.startTime, 1)
            )
        }
    }

    let chapter: ChapterListItem
    let state: State
    /// The current row says "paused" and its bars rest while playback is paused.
    let isPlaying: Bool
    /// Replaces the current row's "in progress" line, for a book that is not the one playing.
    var currentLabel: String?
    let onTap: () -> Void

    private var isCurrent: Bool { if case .current = state { return true }; return false }
    private var isHeard: Bool { if case .heard = state { return true }; return false }

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            HStack(spacing: 18) {
                Group {
                    if isCurrent {
                        PlayingBars(animated: isPlaying)
                    } else {
                        Text(verbatim: "\(chapter.number)")
                            .font(.system(size: 14.5))
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 26)

                VStack(alignment: .leading, spacing: 3) {
                    Text(chapter.displayTitle)
                        .font(.system(size: 16, weight: isCurrent ? .semibold : .regular))
                        .foregroundStyle(isHeard ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                        .lineLimit(1)
                    if let currentLabel, isCurrent {
                        Text(currentLabel)
                            .font(.system(size: 13))
                            .monospacedDigit()
                            .foregroundStyle(.tint)
                    } else if case .current(let remaining, _) = state {
                        Text(String(
                            format: isPlaying
                                ? NSLocalizedString("in progress · -%@", comment: "Chapter table: playing row, time left in the chapter")
                                : NSLocalizedString("paused · -%@", comment: "Chapter table: current row while paused, time left in the chapter"),
                            remaining.clockFormatted
                        ))
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                    }
                }

                Spacer(minLength: 8)

                if isHeard {
                    Text(NSLocalizedString("Listened", comment: "Chapter already heard"))
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                }

                Text(max(chapter.endTime - chapter.startTime, 0).hoursMinutesFormatted)
                    .font(.system(size: 14.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 64, alignment: .trailing)
            }
            .padding(.horizontal, 20)
            .frame(height: isCurrent ? 64 : 58)
            .background { if isCurrent { Color.accentColor.opacity(0.1) } }
            .overlay(alignment: .bottom) {
                if case .current(_, let fraction) = state {
                    ProgressLine(value: fraction, height: 2)
                } else {
                    Rectangle().fill(.quaternary).frame(height: 0.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
