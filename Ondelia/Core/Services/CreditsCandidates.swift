import Foundation
import LibraryModels

/// Which stretches of an audiobook are worth recognising to look for credits.
///
/// Recognising a whole audiobook to find a minute of credits would cost hours of processing, so
/// detection only listens where credits live: the two ends of the audiobook, short chapters, and
/// chapters whose title says so.
enum CreditsCandidates {
    struct Chapter: Equatable, Sendable {
        let title: String
        let range: Range<TimeInterval>
    }

    /// Opening credits rarely run past this.
    static let leading: TimeInterval = 2 * 60
    /// Closing credits are longer: copyright, production, a word from the publisher.
    static let trailing: TimeInterval = 3 * 60
    /// A chapter this short may be nothing but credits, so it is heard in full.
    static let shortChapter: TimeInterval = 5 * 60
    /// A chapter titled like credits is heard in full up to this length.
    static let hintedChapter: TimeInterval = 10 * 60

    private static let hints = [
        "credit", "credits", "generique", "opening", "closing", "intro", "outro", "copyright"
    ]

    /// Whether a chapter title suggests credits. Only ever a reason to listen, never proof.
    static func hintsAtCredits(_ title: String) -> Bool {
        let words = CreditsClassifier.normalised(title)
        return hints.contains { words.contains($0) }
    }

    /// Which credits a title names, when it says: "Closing Credits", "Générique de début".
    static func kind(ofTitle title: String) -> CreditsSpan.Kind? {
        let words = CreditsClassifier.normalised(title)
        if words.contains(where: { ["opening", "intro", "debut"].contains($0) }) { return .opening }
        if words.contains(where: { ["closing", "outro", "fin", "end"].contains($0) }) { return .closing }
        return nil
    }

    /// The stretches to recognise, in start order and without overlap, at most `cap` seconds in
    /// all. Chapters titled like credits come first under the cap, then the two ends of the
    /// audiobook, then the other short chapters.
    static func windows(chapters: [Chapter], duration: TimeInterval, cap: TimeInterval) -> [Range<TimeInterval>] {
        guard duration > 0 else { return [] }
        var wanted: [Range<TimeInterval>] = []
        let hinted = chapters.filter {
            hintsAtCredits($0.title) && $0.range.upperBound - $0.range.lowerBound <= hintedChapter
        }
        wanted += hinted.map(\.range)
        wanted.append(0..<min(leading, duration))
        wanted.append(max(duration - trailing, 0)..<duration)
        wanted += chapters
            .filter { $0.range.upperBound - $0.range.lowerBound <= shortChapter && !hinted.contains($0) }
            .map(\.range)

        var kept: [Range<TimeInterval>] = []
        var total: TimeInterval = 0
        for range in wanted {
            let clamped = max(range.lowerBound, 0)..<max(min(range.upperBound, duration), max(range.lowerBound, 0))
            let added = uncovered(clamped, by: kept)
            guard added > 0 else { continue }
            guard total + added <= cap else { continue }
            kept.append(clamped)
            total += added
        }
        return merged(kept)
    }

    /// Seconds of `range` that none of `others` covers yet.
    private static func uncovered(_ range: Range<TimeInterval>, by others: [Range<TimeInterval>]) -> TimeInterval {
        var remaining = range.upperBound - range.lowerBound
        for other in merged(others) {
            let overlap = min(range.upperBound, other.upperBound) - max(range.lowerBound, other.lowerBound)
            if overlap > 0 { remaining -= overlap }
        }
        return max(remaining, 0)
    }

    private static func merged(_ ranges: [Range<TimeInterval>]) -> [Range<TimeInterval>] {
        var result: [Range<TimeInterval>] = []
        for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = result.last, range.lowerBound <= last.upperBound {
                result[result.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                result.append(range)
            }
        }
        return result
    }
}
