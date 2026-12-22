import Foundation
import SwiftData

@Model
final class ChapterModel {
    var id: UUID = UUID()
    var title: String?
    var chapterNumber: Int16 = 0
    var startTime: Double = 0
    var endTime: Double = 0
    
    var audiobook: AudiobookModel?
    
    init(
        id: UUID = UUID(),
        title: String? = nil,
        chapterNumber: Int16 = 0,
        startTime: Double = 0.0,
        endTime: Double = 0.0
    ) {
        self.id = id
        self.title = title
        self.chapterNumber = chapterNumber
        self.startTime = startTime
        self.endTime = endTime
    }
}

/// A chapter's place in its audiobook, whichever type carries it.
protocol TimelineChapter {
    var startTime: TimeInterval { get }
    var endTime: TimeInterval { get }
}

extension ChapterModel: TimelineChapter {}

/// Every screen, the lock screen, the car and the watch name the current chapter by this one rule.
/// Expects the chapters sorted by start time.
extension RandomAccessCollection where Element: TimelineChapter {
    /// The chapter the listener is in at `time`: the last one that has started, so a gap between
    /// two chapters belongs to the first of them. Nil before the first one.
    func currentIndex(at time: TimeInterval) -> Index? {
        lastIndex { $0.startTime <= time }
    }

    func current(at time: TimeInterval) -> Element? {
        currentIndex(at: time).map { self[$0] }
    }

    /// The span of the chapter around `time` (the first one before it starts), or nil when
    /// there is none with a length.
    func span(at time: TimeInterval) -> ClosedRange<TimeInterval>? {
        guard let chapter = current(at: time) ?? first, chapter.endTime > chapter.startTime else { return nil }
        return chapter.startTime...chapter.endTime
    }
}

extension ChapterModel {
    /// The chapter's own title, or "Chapter 12" in the listener's language.
    var displayTitle: String { Self.displayTitle(title, number: Int(chapterNumber)) }

    /// The title, when it says more than the chapter's number.
    var ownTitle: String? { Self.ownTitle(title, number: Int(chapterNumber)) }

    static func displayTitle(_ title: String?, number: Int) -> String {
        ownTitle(title, number: number) ?? String(
            format: NSLocalizedString("Chapter %d", comment: "Default chapter title with number"), number
        )
    }

    /// Libraries hold the English "Chapter 12" for chapters whose files had no title.
    private static func ownTitle(_ title: String?, number: Int) -> String? {
        guard let title, !title.isEmpty, title != "Chapter \(number)" else { return nil }
        return title
    }
}
