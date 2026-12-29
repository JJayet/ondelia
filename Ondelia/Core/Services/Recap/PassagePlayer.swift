import Foundation
import LibraryModels
import Observation
import Playback

/// Plays a passage again on the spot. The audiobook keeps its place meanwhile, and goes on after it if it was playing.
@MainActor
@Observable
final class PassagePlayer {
    static let shared = PassagePlayer()

    /// The passage being played.
    private(set) var passage: Passage?
    /// How much of it was. Moves several times a second.
    private(set) var fraction = 0.0

    struct Passage: Equatable {
        let audiobookID: UUID
        let range: Range<TimeInterval>
    }

    @ObservationIgnored private let player = AudiobookPlayer()
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var wasPlaying = false

    func isPlaying(_ audiobook: AudiobookModel, from start: TimeInterval) -> Bool {
        passage?.audiobookID == audiobook.id && passage?.range.lowerBound == start
    }

    func toggle(_ audiobook: AudiobookModel, from start: TimeInterval) {
        if isPlaying(audiobook, from: start) { stop() } else { play(audiobook, from: start) }
    }

    private func play(_ audiobook: AudiobookModel, from start: TimeInterval) {
        let position = audiobook.isFinished ? audiobook.duration : audiobook.latestPosition
        guard let audio = RecapAudio.of(audiobook), let range = RecapPassage.heard(from: start, upTo: position) else { return }
        let main = GlobalAudioManager.shared
        // One passage after another: the audiobook still goes on after the last one.
        let isMainOn = main.isPlaying() || main.pendingAutoplay
        let goesOn = wasPlaying || isMainOn
        silence()
        RecapPlayer.shared.pause()
        if isMainOn { main.pausePlayback() }
        wasPlaying = goesOn
        passage = Passage(audiobookID: audiobook.id, range: range)
        opening = Task { [self] in
            await main.activateAudioSession()
            // Loaded now, it would take the place of the passage asked for since.
            guard !Task.isCancelled else { return }
            guard await player.load(at: audio.url, fallbackDuration: audio.duration), !Task.isCancelled else {
                if !Task.isCancelled { stop() }
                return
            }
            player.volume = main.player?.volume ?? 1
            player.setPlaybackRate(main.storedSpeed(for: audiobook))
            player.onTick = { [weak self] _, time in self?.reached(time) }
            player.onPlaybackEnded = { [weak self] in self?.stop() }
            player.onPlaybackFailed = { [weak self] in self?.stop() }
            player.seek(to: range.lowerBound)
            // It may end where the listener is.
            guard player.end(at: range.upperBound) else { return stop() }
            player.play()
        }
    }

    private func reached(_ time: TimeInterval) {
        guard let range = passage?.range else { return }
        fraction = min(max((time - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        if time >= range.upperBound { stop() }
    }

    /// `goesOn` is off when something else is about to play, or nothing should.
    func stop(goesOn: Bool = true) {
        guard passage != nil else { return }
        let resumes = goesOn && wasPlaying
        silence()
        if resumes { GlobalAudioManager.shared.resumePlayback() }
    }

    private func silence() {
        opening?.cancel()
        player.tearDown()
        (passage, fraction, wasPlaying) = (nil, 0, false)
    }
}
