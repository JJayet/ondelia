import Foundation

/// Finds the pauses in a narration from how loud it is, moment by moment. Pure, so the rules
/// can be checked without a file.
struct PauseFinder {
    /// The length of the stretches the loudness is measured over.
    static let window: TimeInterval = 0.02
    /// Shorter gaps are the rhythm of the narrator.
    static let shortest: TimeInterval = 0.7
    /// Left at the listener's speed on either side: the end of a word fades out, and the
    /// player takes a moment to slow down again before the next one.
    static let leadIn: TimeInterval = 0.15
    static let leadOut: TimeInterval = 0.25
    /// Quieter than this next to the voice is a pause: 28 dB down.
    private static let quietRatio: Float = 0.04
    /// Nothing louder than this is one, however loud the voice: -38 dBFS.
    private static let quietCeiling: Float = 0.0126
    /// How much of the voice's level is left after a window without it: half after 10 s or so.
    private static let decay: Float = 0.9986

    private var voice: Float = 0
    private var quietSince: TimeInterval?

    /// The next window, `level` being its RMS. The pause it ends, if it ends one.
    mutating func add(level: Float, at time: TimeInterval) -> Range<TimeInterval>? {
        voice = max(level, voice * Self.decay)
        if level <= min(voice * Self.quietRatio, Self.quietCeiling) || level == 0 {
            if quietSince == nil { quietSince = time }
            return nil
        }
        return end(at: time)
    }

    /// The stretch being measured ends here, perhaps in the middle of a pause.
    mutating func end(at time: TimeInterval) -> Range<TimeInterval>? {
        defer { quietSince = nil }
        guard let quietSince, time - quietSince >= Self.shortest else { return nil }
        return (quietSince + Self.leadIn)..<(time - Self.leadOut)
    }
}

/// How pauses are played.
enum PauseSkip {
    /// Settings key. Synced: the choice belongs to the listener, not the device.
    static let key = "playback.shortensPauses"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    /// Past this, a tick would cover so much that it could pass for a seek:
    /// see `CreditsSkip.largestTick`.
    private static let fastest: Float = 5

    /// The speed for a pause, at a listener's speed of `rate`.
    static func rate(at rate: Float) -> Float { max(rate, min(rate * 3, fastest)) }

    /// The pause playback is in or about to reach before the next tick.
    /// `stops` are places a jump or a stop is timed to: a pause around one plays as it is.
    static func upcoming(
        at position: TimeInterval, rate: Double, pauses: [Range<TimeInterval>], stops: [TimeInterval]
    ) -> Range<TimeInterval>? {
        guard rate > 0, let pause = pauses.first(where: { $0.upperBound > position }),
              pause.lowerBound - position <= CreditsSkip.lookahead * rate,
              // Too little of it left to be worth a change of speed.
              pause.upperBound - max(position, pause.lowerBound) >= 0.2 else { return nil }
        let isNearStop = stops.contains { $0 > pause.lowerBound - 2 * rate && $0 < pause.upperBound + 2 * rate }
        return isNearStop ? nil : pause
    }

    /// Listening time saved by playing `distance` of the audiobook at `fast` instead of `rate`.
    static func saved(over distance: TimeInterval, rate: Float, fast: Float) -> TimeInterval {
        guard distance > 0, rate > 0, fast > rate else { return 0 }
        return distance / Double(rate) - distance / Double(fast)
    }
}
