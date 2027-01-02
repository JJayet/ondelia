import LibraryModels
import SwiftUI

/// One chapter as the list shows it: a plain value, read from the model once.
///
/// Rows built on `ChapterModel` read SwiftData on every pass, and the player's sheet was
/// rebuilt on each 4 Hz playback tick, so the list re-read every visible chapter while it
/// was being scrolled.
struct ChapterListItem: TimelineChapter, Identifiable, Equatable, Sendable {
    let id: UUID
    let number: Int
    let title: String?
    let startTime: TimeInterval
    let endTime: TimeInterval
    /// Set when the chapter is nothing but opening or closing credits.
    let credits: CreditsSpan.Kind?

    init(
        id: UUID,
        number: Int,
        title: String?,
        startTime: TimeInterval,
        endTime: TimeInterval,
        credits: CreditsSpan.Kind? = nil
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.startTime = startTime
        self.endTime = endTime
        self.credits = credits
    }

    init(_ chapter: ChapterModel, credits spans: [CreditsSpan] = []) {
        let range = chapter.startTime..<max(chapter.endTime, chapter.startTime)
        self.init(
            id: chapter.id,
            number: Int(chapter.chapterNumber),
            title: chapter.title,
            startTime: chapter.startTime,
            endTime: chapter.endTime,
            credits: range.isEmpty ? nil : spans.covering(range)?.kind
        )
    }

    /// The chapter's own title, or "Chapter 12".
    var displayTitle: String {
        ChapterModel.displayTitle(title, number: number)
    }
}

/// The chapters of an audiobook, the one being heard marked and scrolled to when they appear.
struct ChapterListView: View {
    let audiobook: AudiobookModel
    /// Beside the player for as long as it is open: it keeps the chapter being heard in view.
    var followsPlayback = false
    let onChapterTap: (ChapterListItem) -> Void

    var body: some View {
        // Read here, so Observation rebuilds the list when the chapters themselves change.
        // The credits too: marking a chapter below has to redraw it.
        let credits = CreditsStore.shared.spans(for: audiobook.id)
        let items = audiobook.sortedChapters.map { ChapterListItem($0, credits: credits) }
        ChapterListClock(audiobook: audiobook, items: items, followsPlayback: followsPlayback, onTap: onChapterTap)
    }
}

/// The only layer that watches the clock. It turns the playback position into a chapter id,
/// and the rows below only rebuild when that id changes.
private struct ChapterListClock: View {
    let audiobook: AudiobookModel
    let items: [ChapterListItem]
    let followsPlayback: Bool
    let onTap: (ChapterListItem) -> Void
    private let audio = GlobalAudioManager.shared

    var body: some View {
        ChapterRows(
            items: items,
            currentID: audiobook.hasCurrentChapter ? items.current(at: audio.position(in: audiobook))?.id : nil,
            isPlaying: audio.currentAudiobook?.id == audiobook.id && audio.playbackState == .playing,
            followsPlayback: followsPlayback,
            onTap: onTap,
            onMark: { item, kind in
                let range = item.startTime..<item.endTime
                if let kind {
                    CreditsStore.shared.mark(range, as: kind, in: audiobook.id)
                } else {
                    CreditsStore.shared.unmark(range, in: audiobook.id)
                }
            }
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
    let followsPlayback: Bool
    let onTap: (ChapterListItem) -> Void
    /// The listener marks a chapter as opening or closing credits, or, with nil, as neither.
    let onMark: (ChapterListItem, CreditsSpan.Kind?) -> Void
    /// In a sheet, the rows come up one after another as it opens.
    @State private var isEntering = true
    /// The chapter the mark comes from, once there is another.
    @State private var previousID: ChapterListItem.ID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.currentID == rhs.currentID && lhs.isPlaying == rhs.isPlaying && lhs.items == rhs.items
    }

    var body: some View {
        let current = items.firstIndex { $0.id == currentID }
        let previous = items.firstIndex { $0.id == previousID }
        // Clear of the rows far from both.
        let glide = CGFloat(min(max((previous ?? current ?? 0) - (current ?? 0), -8), 8)) * 54
        return ScrollViewReader { proxy in
            List(Array(items.enumerated()), id: \.element.id) { index, item in
                ChapterRowView(chapter: item, isCurrent: item.id == currentID, isPlaying: isPlaying, markGlide: glide) {
                    onTap(item)
                }
                .rises(
                    // About five rows show over the one it opens on.
                    min(max(index - max((current ?? 0) - 5, 0), 0), 14), by: 84, every: 0.028, after: 0.04,
                    when: isEntering && !followsPlayback
                )
                .contextMenu { creditsMenu(for: item) }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                .id(item.id)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.vertical, 4, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 54)
            .onAppear {
                guard let currentID else { return }
                proxy.scrollTo(currentID, anchor: .center)
            }
            // The position is still 0 as the player opens: the chapter is known once the audiobook
            // has loaded.
            .task {
                try? await Task.sleep(for: .seconds(1))
                isEntering = false
            }
            .onChange(of: currentID, initial: true) { old, _ in previousID = old }
            .onChange(of: currentID) { _, id in
                guard followsPlayback, let id else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }
}

extension ChapterRows {
    /// A chapter that is nothing but credits is marked as a whole; credits inside a chapter
    /// are not something this list can point at.
    @ViewBuilder
    fileprivate func creditsMenu(for item: ChapterListItem) -> some View {
        if item.credits != nil {
            Button {
                withHapticFeedback { onMark(item, nil) }
            } label: {
                Label(
                    NSLocalizedString("Not Credits", comment: "Chapter list: this chapter is not opening or closing credits"),
                    systemImage: "text.badge.xmark"
                )
            }
        } else if item.endTime > item.startTime {
            Button {
                withHapticFeedback { onMark(item, .opening) }
            } label: {
                Label(
                    NSLocalizedString("Mark as Opening Credits", comment: "Chapter list: mark a chapter as opening credits"),
                    systemImage: "text.badge.checkmark"
                )
            }
            Button {
                withHapticFeedback { onMark(item, .closing) }
            } label: {
                Label(
                    NSLocalizedString("Mark as Closing Credits", comment: "Chapter list: mark a chapter as closing credits"),
                    systemImage: "text.badge.checkmark"
                )
            }
        }
    }
}

extension CreditsSpan.Kind {
    /// "Opening credits" or "Closing credits".
    var title: String {
        switch self {
        case .opening: NSLocalizedString("Opening credits", comment: "The credits at the start of an audiobook or one of its parts")
        case .closing: NSLocalizedString("Closing credits", comment: "The credits at the end of an audiobook or one of its parts")
        }
    }
}
