import Foundation
import Playback

/// Plays the pauses in a narration faster, when the listener asked for that.
///
/// They are found by reading the file a few minutes ahead of playback, so only audiobooks on
/// this device have them; a streamed one plays as it is. Sped up rather than jumped over: a
/// jump that lands late takes a word with it, a speed that settles late only hurries one.
@MainActor
final class PauseSkipper {
    /// Read at a time, and how close playback gets to the end of what was read before more is.
    private static let stretch: TimeInterval = 180
    private static let reserve: TimeInterval = 60

    private weak var player: AudiobookPlayer?
    /// In seconds of the audiobook, in order.
    private var pauses: [Range<TimeInterval>] = []
    private var scanned: Range<TimeInterval> = 0..<0
    /// Where the read under way ends, or the last one did.
    private var readingTo: TimeInterval = 0
    private var scan: Task<Void, Never>?
    private var hurry: Task<Void, Never>?

    /// Called on every playback tick. `saved` is told the listening time a pause cost less.
    func tick(
        _ player: AudiobookPlayer, at position: TimeInterval, stops: @autoclosure () -> [TimeInterval],
        saved: @escaping @MainActor (TimeInterval) -> Void
    ) {
        if player !== self.player { reset(to: player) }
        guard PauseSkip.isOn, player.isPlaying else { return }
        readAhead(of: position, in: player)
        guard hurry == nil, let pause = PauseSkip.upcoming(
            at: position, rate: Double(player.playbackRate), pauses: pauses, stops: stops()
        ) else { return }
        hurry = Task { [weak self, weak player] in
            defer { self?.hurry = nil }
            guard let player, let time = await Self.play(pause, on: player) else { return }
            saved(time)
        }
    }

    /// Waits for the pause, speeds through it, and slows down. The listening time it saved.
    private static func play(_ pause: Range<TimeInterval>, on player: AudiobookPlayer) async -> TimeInterval? {
        let rate = player.playbackRate
        await sleep((pause.lowerBound - player.livePosition) / Double(rate))
        // Paused, moved elsewhere or at another speed meanwhile.
        let start = player.livePosition
        guard player.isPlaying, player.playbackRate == rate,
              start > pause.lowerBound - PauseFinder.leadIn, start < pause.upperBound else { return nil }
        let fast = PauseSkip.rate(at: rate)
        guard player.hurry(at: fast) else { return nil }
        await sleep((pause.upperBound - start) / Double(fast))
        // Ended by the listener: where it got to is not known any more.
        guard player.endHurry() else { return nil }
        return PauseSkip.saved(over: min(player.livePosition, pause.upperBound) - start, rate: rate, fast: fast)
    }

    private static func sleep(_ seconds: TimeInterval) async {
        guard seconds > 0 else { return }
        try? await Task.sleep(for: .seconds(seconds), tolerance: .zero)
    }

    private func reset(to player: AudiobookPlayer) {
        self.player = player
        startOver(at: 0)
    }

    private func startOver(at position: TimeInterval) {
        scan?.cancel()
        scan = nil
        pauses = []
        scanned = position..<position
        readingTo = position
    }

    private func readAhead(of position: TimeInterval, in player: AudiobookPlayer) {
        if position < scanned.lowerBound || position > readingTo { startOver(at: position) }
        guard scan == nil, scanned.upperBound - position < Self.reserve,
              scanned.upperBound < player.duration else { return }
        let track = player.tracks[player.trackIndex(at: scanned.upperBound)]
        guard track.url.isFileURL else { return }
        let start = max(scanned.upperBound, track.start)
        let end = min(start + Self.stretch, track.end)
        readingTo = end

        scan = Task(priority: .utility) { [weak self] in
            var found: [Range<TimeInterval>] = []
            do {
                found = try await PauseScanner.pauses(in: track.url, from: start - track.start, to: end - track.start)
            } catch is CancellationError {
                return
            } catch {
                // Counted as read, so it is not tried again on every tick.
                Log.audio.error("Pauses not found: \(error.localizedDescription)")
            }
            // Started over while the file was being read: a newer scan is in its place.
            guard let self, !Task.isCancelled else { return }
            self.scan = nil
            // What is well behind playback is forgotten, or a long book would keep it all.
            let kept = max(self.scanned.lowerBound, min(position - Self.reserve, end))
            self.pauses.removeAll { $0.upperBound < kept }
            self.pauses += found.map { ($0.lowerBound + track.start)..<($0.upperBound + track.start) }
            self.scanned = kept..<max(end, kept)
        }
    }
}
