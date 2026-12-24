import Foundation
import LibraryModels

/// What the listener wants done with opening and closing credits.
enum CreditsSkipMode: String, CaseIterable, Sendable {
    /// Credits play like the rest of the audiobook.
    case off
    /// The player offers a Skip button while credits play.
    case button
    /// Playback jumps over credits on its own, with an undo.
    case automatic

    /// Settings key. Synced: the choice belongs to the listener, not the device.
    static let key = "playback.creditsMode"
    static let fallback = CreditsSkipMode.button

    static var current: CreditsSkipMode {
        UserDefaults.standard.string(forKey: key).flatMap(CreditsSkipMode.init) ?? fallback
    }
}

/// Decides when playback steps over credits. Pure, so the rules can be checked without a player.
enum CreditsSkip {
    enum Decision: Equatable {
        /// Jump to `target`; `spans` are the credits passed, the first being the one entered.
        case skip(to: TimeInterval, spans: [CreditsSpan])
    }

    /// The longest step between two playback ticks that is still playback and not a seek. A
    /// tick is a quarter of a second of wall clock; at the fastest speed that is under a second
    /// of the audiobook.
    static let largestTick: TimeInterval = 2
    /// How far into a span playback may already be and still count as just entering it: the
    /// tick that notices the start is always a little past it, and a book resumed right at the
    /// start of credits has not crossed anything.
    static let entrySlack: TimeInterval = 1
    /// Left unplayed before the end of the audiobook when credits run to it, so the player
    /// reaches its end the ordinary way and records the Finish itself.
    static let endMargin: TimeInterval = 0.3

    /// A span found while playback is already this far into it is still skipped: the scan of an
    /// audiobook played for the first time can land a moment after its opening credits start.
    static let lateEntry: TimeInterval = 30

    /// How far ahead of playback, in seconds of listening, a tick looks for credits: a little
    /// more than the time to the next tick, so none slips through between two.
    static let lookahead: TimeInterval = 0.4
    /// How long before credits start the jump over them is made. Noticing them once they play
    /// let up to a tick of them be heard.
    static let lead: TimeInterval = 0.03

    /// The credits playback runs into before the next tick, and what to do as it does.
    static func upcoming(
        at current: TimeInterval,
        rate: Double,
        spans: [CreditsSpan],
        held: Set<CreditsSpan.ID>,
        duration: TimeInterval
    ) -> (start: TimeInterval, decision: Decision)? {
        guard current.isFinite, rate > 0, let next = spans.first(where: { $0.start > current }),
              next.start - current <= lookahead * rate,
              let decision = Self.decision(from: next.start, to: next.start, spans: spans, held: held, duration: duration)
        else { return nil }
        return (next.start, decision)
    }

    /// What to do after playback moved from `previous` to `current`.
    ///
    /// Only playback running into credits skips them. A seek into credits, or a position
    /// already well inside them, is the listener choosing to hear them. `held` are the spans
    /// to leave alone: ones the listener seeked into, or went back to after a skip.
    /// - Parameter spans: the audiobook's spans, dismissed ones excluded, in start order.
    static func decision(
        from previous: TimeInterval,
        to current: TimeInterval,
        spans: [CreditsSpan],
        held: Set<CreditsSpan.ID>,
        duration: TimeInterval
    ) -> Decision? {
        guard previous.isFinite, current.isFinite, current >= previous, current - previous <= largestTick else {
            return nil
        }
        guard let entered = spans.first(where: {
            $0.contains(current) && previous <= $0.start + entrySlack && !held.contains($0.id)
        }) else { return nil }

        let run = spans.run(from: entered)
        var target = run.end
        if duration > 0, target >= duration - endMargin {
            target = duration - endMargin
        }
        // Nothing worth a jump: the credits are over within the tick anyway.
        guard target > current + endMargin else { return nil }
        return .skip(to: target, spans: run.spans)
    }
}
