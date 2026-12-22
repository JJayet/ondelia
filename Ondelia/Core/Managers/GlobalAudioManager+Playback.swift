import Foundation
import SwiftUI

// MARK: - Playback controls and helpers
//
// One player means these are all plain forwarding now. Each of them used to branch on
// `useMultiFileEngine` and address one of two engines.
extension GlobalAudioManager {
    func pausePlayback() {
        cancelDelayedStart()
        // A pause during a load is the listener's latest word: the queued autoplay is off.
        pendingAutoplay = false
        player?.pause()
        playbackState = .paused
        playbackStateDidChange()
    }

    func resumePlayback() {
        cancelDelayedStart()
        guard playbackState != .failed else {
            retryPlayback()
            return
        }
        guard let player else {
            // Nothing to resume yet: remember the intent so the load can honour it.
            if isLoading { pendingAutoplay = true }
            return
        }
        // Opened at launch with the session off: turn it on first. Queued like a load, so a
        // pause in between still wins. Cleared before the hop so a failed activation cannot loop.
        if audioSessionDeferred {
            audioSessionDeferred = false
            pendingAutoplay = true
            Task {
                await activateAudioSession()
                startPendingPlaybackIfNeeded()
            }
            return
        }
        // A finished book sits at its end: playing it again means from the start.
        if let book = currentAudiobook, book.isFinished {
            if player.currentTime >= player.duration - ListenerState.finishThreshold {
                player.seek(to: 0)
            }
            // Playing it again is a re-listen: it is In Progress again. The earlier Finish
            // stays in the listening log (only the listener's own unmarking retracts it).
            ListenerState.shared.apply(.unfinish, to: book, from: .player)
        }
        // Before the play, so the seek lands while the book is still silent.
        applySmartRewind()
        player.play()
        playbackState = .playing
        playbackStateDidChange()
        startAutomaticSleepTimerIfEnabled()
        // Feeds the system's media suggestions — the row of covers in Control Center.
        if let currentAudiobook {
            MediaIntentDonations.donatePlayback(of: currentAudiobook)
        }
    }

    /// Only used when entering the full player from a book or library play action.
    func startPlaybackAfterOpeningBook() {
        cancelDelayedStart()
        guard !isPlaying() else { return }
        let stored = UserDefaults.standard.object(forKey: "playback.bookOpeningDelayMS") as? Int ?? 200
        let milliseconds = [0, 100, 200, 500].contains(stored) ? stored : 200
        guard milliseconds > 0 else {
            resumePlayback()
            return
        }
        let bookID = currentAudiobook?.id
        delayedStartTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(milliseconds))
            } catch {
                return
            }
            guard let self, self.currentAudiobook?.id == bookID else { return }
            self.delayedStartTask = nil
            self.resumePlayback()
        }
    }

    func cancelDelayedStart() {
        delayedStartTask?.cancel()
        delayedStartTask = nil
    }

    func stopPlayback() {
        cancelDelayedStart()
        pendingAutoplay = false
        player?.pause()
        playbackState = .stopped
        playbackStateDidChange()
    }

    func togglePlayback() {
        if isPlaying() {
            pausePlayback()
        } else {
            resumePlayback()
        }
    }

    func isPlaying() -> Bool { player?.isPlaying ?? false }
    func getCurrentTime() -> TimeInterval { player?.currentTime ?? 0 }
    func getDuration() -> TimeInterval { player?.duration ?? 0 }

    /// Where the listener is in `audiobook`: the player's clock while it holds it, the saved
    /// position otherwise.
    func position(in audiobook: AudiobookModel) -> TimeInterval {
        currentAudiobook?.id == audiobook.id && player != nil ? getCurrentTime() : audiobook.currentPosition
    }

    func getPlaybackRate() -> Float { player?.playbackRate ?? 1 }

    func setPlaybackRate(_ rate: Float) {
        rememberSpeed(rate)
        player?.setPlaybackRate(rate)
        playbackStateDidChange()
    }

    /// Defaults to the interval chosen in Settings, so every caller that has no interval of
    /// its own — mini player, widget, App Intents — follows the setting instead of a literal.
    func skipForward(_ interval: TimeInterval = ThemeManager.shared.skipForwardInterval.seconds) {
        player?.skipForward(interval)
        playbackStateDidChange()
    }

    func skipBackward(_ interval: TimeInterval = ThemeManager.shared.skipBackInterval.seconds) {
        player?.skipBackward(interval)
        playbackStateDidChange()
    }

    /// Start of the next chapter. Does nothing on the last one, and nothing without chapters.
    func skipToNextChapter() {
        let now = getCurrentTime()
        guard let next = currentAudiobook?.sortedChapters
            .first(where: { $0.startTime > now + 1 && !isSkippedCredits($0) })
        else { return }
        seek(to: next.startTime)
    }

    /// Start of the current chapter, or of the previous one when already at the top of this
    /// one — the same rule every music player uses for its back button.
    func skipToPreviousChapter() {
        let chapters = currentAudiobook?.sortedChapters ?? []
        let now = getCurrentTime()
        guard let current = chapters.last(where: { $0.startTime <= now }) else {
            seek(to: 0)
            return
        }
        guard now - current.startTime <= 3 else {
            seek(to: current.startTime)
            return
        }
        let index = chapters.firstIndex { $0.id == current.id } ?? 0
        // Past any chapter that is nothing but credits, as playback itself would go.
        let previous = chapters[..<index].last { !isSkippedCredits($0) }
        seek(to: previous?.startTime ?? current.startTime)
    }

    /// `rememberOrigin` is off for seeks the listener did not make, such as a position arriving
    /// from the watch, so they never show an undo.
    func seek(to time: TimeInterval, rememberOrigin: Bool = true) {
        // A chapter or bookmark tapped while the book is still loading has nothing to seek yet;
        // the load applies it when the player exists.
        guard let player else {
            if isLoading { pendingSeek = time }
            return
        }
        if rememberOrigin {
            rememberSeekOrigin(player.currentTime, target: time)
            // The listener chose this spot: credits there play.
            holdCredits(at: time)
        }
        performSeek(to: time)
    }

    /// `silently` when nothing should be heard until playback is there: see `AudiobookPlayer.jump`.
    func performSeek(to time: TimeInterval, silently: Bool = false) {
        guard let player else { return }
        if silently { player.jump(to: time) } else { player.seek(to: time) }
        // A deliberate jump is worth writing straight away rather than waiting for the save timer.
        persistProgress(seek: true)
        playbackStateDidChange()
    }

    // MARK: - Now Playing Snapshot
    func publishPlaybackSnapshot(reloadTimeline: Bool = false) {
        NowPlayingSharedStore.write(
            audiobook: currentAudiobook,
            isPlaying: playbackState == .playing,
            currentTime: getCurrentTime(),
            duration: getDuration(),
            coverImageData: currentAudiobook?.coverImageData,
            playbackRate: getPlaybackRate(),
            reloadTimeline: reloadTimeline
        )
    }

    // MARK: - Utility Functions
}
