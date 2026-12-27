import Foundation

/// Opening or closing credits on an audiobook's timeline, as a value.
///
/// The publisher's bumper, the spoken title, author and narrator, a dedication, an epigraph,
/// production and copyright lines, acknowledgements, and the music around them. Never a
/// prologue, a foreword or an epilogue: those are the audiobook.
public struct CreditsSpan: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case opening, closing
    }

    public enum Source: String, Sendable {
        /// Found on the device, from the transcript.
        case detected
        /// Marked by the listener.
        case listener
    }

    public let id: UUID
    public let start: TimeInterval
    public let end: TimeInterval
    public let kind: Kind
    public var source: Source = .listener
    public var confidence: Double = 1
    public var isDismissed = false

    public init(
        id: UUID,
        start: TimeInterval,
        end: TimeInterval,
        kind: Kind,
        source: Source = .listener,
        confidence: Double = 1,
        isDismissed: Bool = false
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.kind = kind
        self.source = source
        self.confidence = confidence
        self.isDismissed = isDismissed
    }

    public var range: Range<TimeInterval> { start..<max(end, start) }

    public func contains(_ time: TimeInterval) -> Bool { time >= start && time < end }

    /// A detected span at or above this is sure enough to skip and to show; below, it is only
    /// a suggestion for the listener to confirm.
    public static let sureConfidence = 0.8

    /// Whether playback may act on the span: the listener's own, or a detection sure of itself.
    public var isSure: Bool { source == .listener || confidence >= Self.sureConfidence }

    /// How far a span may start after, or end before, a chapter's own bounds and still be the
    /// whole chapter: chapter marks and detected spans rarely agree to the frame.
    public static let boundsSlack: TimeInterval = 1
}

extension [CreditsSpan] {
    /// The span under `time`, if any.
    public func span(at time: TimeInterval) -> CreditsSpan? {
        first { $0.contains(time) }
    }

    /// The span that takes up the whole of `range`, such as a chapter that is nothing but credits.
    public func covering(_ range: Range<TimeInterval>) -> CreditsSpan? {
        first {
            $0.start <= range.lowerBound + CreditsSpan.boundsSlack && $0.end >= range.upperBound - CreditsSpan.boundsSlack
        }
    }

    /// Where the credits starting with `span` end, running on through any that follow at once:
    /// closing credits are often followed by the next part's opening ones. Also every span
    /// passed on the way. Expects start order.
    public func run(from span: CreditsSpan) -> (end: TimeInterval, spans: [CreditsSpan]) {
        var end = span.end
        var passed = [span]
        for next in self where next.id != span.id && next.start >= span.start {
            guard next.start <= end + CreditsSpan.boundsSlack else { continue }
            if next.end > end { end = next.end }
            passed.append(next)
        }
        return (end, passed)
    }
}
