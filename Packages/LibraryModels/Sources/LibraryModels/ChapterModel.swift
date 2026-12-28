import Foundation
import SwiftData

@Model
public final class ChapterModel {
    public var id: UUID = UUID()
    public var title: String?
    public var chapterNumber: Int16 = 0
    public var startTime: Double = 0
    public var endTime: Double = 0
    
    public var audiobook: AudiobookModel?
    
    public init(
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
public protocol TimelineChapter {
    var startTime: TimeInterval { get }
    var endTime: TimeInterval { get }
}

extension ChapterModel: TimelineChapter {}

/// Every screen, the lock screen, the car and the watch name the current chapter by this one rule.
/// Expects the chapters sorted by start time.
extension RandomAccessCollection where Element: TimelineChapter {
    /// The chapter the listener is in at `time`: the last one that has started, so a gap between
    /// two chapters belongs to the first of them. Nil before the first one.
    public func currentIndex(at time: TimeInterval) -> Index? {
        lastIndex { $0.startTime <= time }
    }

    public func current(at time: TimeInterval) -> Element? {
        currentIndex(at: time).map { self[$0] }
    }

    /// The span of the chapter around `time` (the first one before it starts), or nil when
    /// there is none with a length.
    public func span(at time: TimeInterval) -> ClosedRange<TimeInterval>? {
        guard let chapter = current(at: time) ?? first, chapter.endTime > chapter.startTime else { return nil }
        return chapter.startTime...chapter.endTime
    }
}

extension Array where Element: TimelineChapter {
    /// The rows to list where there is no room for them all: `limit` of them around the current one,
    /// `before` of which come before it.
    public func window(around current: Int, limit: Int, before: Int) -> Range<Int> {
        guard limit > 0, count > limit else { return indices }
        let start = Swift.min(Swift.max(current - before, 0), count - limit)
        return start..<(start + limit)
    }
}
