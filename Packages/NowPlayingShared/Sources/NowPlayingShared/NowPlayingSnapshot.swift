import Foundation

/// The audiobook being played, as far as a widget needs to know it.
public struct NowPlayingBook: Sendable, Equatable {
    public let id: UUID
    public let title: String?
    public let author: String?

    public init(id: UUID, title: String?, author: String?) {
        self.id = id
        self.title = title
        self.author = author
    }
}

/// The chapter around the playhead. Its number counts from 1, its times from the start of the
/// audiobook.
public struct NowPlayingChapter: Sendable, Equatable {
    public let title: String?
    public let number: Int
    public let start: TimeInterval
    public let end: TimeInterval

    public init(title: String?, number: Int, start: TimeInterval, end: TimeInterval) {
        self.title = title
        self.number = number
        self.start = start
        self.end = end
    }
}

/// What is playing, and where. Read from the store as of now: a playing audiobook has moved on
/// since it was written.
public struct NowPlayingSnapshot: Sendable, Equatable {
    /// Nil until something has been played.
    public let title: String?
    public let author: String?
    public let isPlaying: Bool
    public private(set) var current: TimeInterval
    public let duration: TimeInterval
    public let cover: Data?
    public let playbackRate: Float
    /// Only the watch app writes one.
    public let chapter: NowPlayingChapter?

    /// The snapshot as it is once playback has moved `distance` through the audiobook, for a
    /// timeline entry in the future. Nothing moves while paused.
    public func advanced(by distance: TimeInterval) -> NowPlayingSnapshot {
        guard isPlaying, distance > 0 else { return self }
        var later = self
        later.current = min(current + distance, max(duration, current))
        return later
    }

    /// The chapter `progressPercent` is a part of. Nil for one whose end the file did not say.
    public var measuredChapter: NowPlayingChapter? {
        guard let chapter, chapter.end > chapter.start else { return nil }
        return chapter
    }

    /// Percent of `measuredChapter`, falling back to percent of the whole audiobook when
    /// there is none.
    public var progressPercent: Int {
        if let chapter = measuredChapter {
            return Self.percent(current - chapter.start, of: chapter.end - chapter.start)
        }
        return duration > 0 ? Self.percent(current, of: duration) : 0
    }

    /// Time left in the audiobook, not the chapter.
    public var remainingInBook: TimeInterval { max(duration - current, 0) }

    private static func percent(_ part: TimeInterval, of whole: TimeInterval) -> Int {
        Int((min(max(part / whole, 0), 1) * 100).rounded())
    }
}
