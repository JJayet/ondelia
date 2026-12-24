import Foundation
import Testing

/// Waits for `condition`, looking at it every `pollIntervalNanoseconds` for `timeout` in all.
///
/// Counted in looks rather than by the clock: the CI simulator has no audio output, and AVFoundation
/// can hold the main thread there for some 20 s. By the clock, the wait was then over before the
/// condition had been looked at again.
@MainActor
func waitUntil(
    timeout: TimeInterval = 3,
    pollIntervalNanoseconds: UInt64 = 20_000_000,
    _ condition: @MainActor () -> Bool
) async -> Bool {
    let looks = Int(timeout * 1_000_000_000 / Double(pollIntervalNanoseconds))
    for _ in 0..<looks {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: pollIntervalNanoseconds)
    }
    return condition()
}

extension Trait where Self == ConditionTrait {
    /// For tests that wait for audio to play in real time. The CI simulator has no audio output and
    /// playback there stalls at random, so these run locally only. CI sets `TEST_RUNNER_CI`, which
    /// xcodebuild passes to the tests as `CI`.
    static var needsRealTimePlayback: Self {
        .disabled(
            if: !(ProcessInfo.processInfo.environment["CI"] ?? "").isEmpty,
            "Real-time playback stalls on the CI simulator"
        )
    }
}
