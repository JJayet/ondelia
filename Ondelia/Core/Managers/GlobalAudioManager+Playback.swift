import Foundation
import LibraryModels
import NowPlayingShared
import SwiftUI

// MARK: - Playback controls and helpers
extension GlobalAudioManager {
    func pausePlayback() {
        // A pause during a load, a call, or behind the summary, is the listener's latest word: nothing goes on by itself.
        (pendingAutoplay, isSetAside, wasPlayingBeforeInterruption) = (false, false, false)
        player?.pause()
        playbackState = .paused
        playbackStateDidChange()
    }

    func resumePlayback() {
        // The listener wants the audiobook itself.
        (isSetAside, isCovered, isInterrupted) = (false, false, false)
        RecapPlayer.shared.end()
        PassagePlayer.shared.stop(goesOn: false)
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
                if goesOnToNext() { return }
                player.seek(to: 0)
            }
            // Playing it again is a re-listen: it is In Progress again. The earlier Finish
            // stays in the listening log (only the listener's own unmarking retracts it).
            ListenerState.shared.apply(.unfinish, to: book, from: .player)
        }
        dropNext()
        // Before the play, so the seek lands while the book is still silent.
        applySmartRewind()
        player.play()
        playbackState = .playing
        playbackStateDidChange()
        startAutomaticSleepTimerIfEnabled()
        if let currentAudiobook {
            // One that opened by itself at launch may still be waiting there.
            PlayQueue.shared.start(currentAudiobook)
            // An audiobook played for the first time: its opening credits are found within a second
            // or two, the rest while it plays. Does nothing for one that was scanned before.
            if awaitsCreditsScan {
                awaitsCreditsScan = false
                CreditsDetector.shared.detect(currentAudiobook, near: getCurrentTime())
            }
            // Feeds the system's media suggestions — the row of covers in Control Center.
            MediaIntentDonations.donatePlayback(of: currentAudiobook)
        }
    }

    /// Plays the book just opened from a book or library play action, as soon as it has loaded.
    func startPlaybackAfterOpeningBook() {
        guard !isPlaying() else { return }
        resumePlayback()
    }

    /// Plays an audiobook from its start, wherever its position is. Marked as finished by hand,
    /// one can sit anywhere, and `resumePlayback` starts over only from the end.
    func playFromStart(_ audiobook: AudiobookModel) {
        if currentAudiobook?.id == audiobook.id, playbackState == .failed {
            retryPlayback()
        } else {
            loadAudiobook(audiobook)
        }
        // While it loads, this is where the load will go.
        seek(to: 0, rememberOrigin: false)
        startPlaybackAfterOpeningBook()
    }

    /// Sends an audiobook back to its start, for the listener to begin it again one day. In the player, it stops.
    func resetProgress(of audiobook: AudiobookModel) {
        if RecapPlayer.shared.audiobook?.id == audiobook.id { RecapPlayer.shared.end() }
        if currentAudiobook?.id == audiobook.id {
            // Playing, the next save would write the old place back.
            if playbackState == .playing || isLoading { pausePlayback() }
            pendingSeek = nil
            clearUndoSeek()
            heldCredits = []
            // The end of a chapter now far ahead.
            if sleepChapterEnd != nil { cancelSleepTimer() }
        }
        ListenerState.shared.apply(.reset, to: audiobook, from: .listener)
    }

    func stopPlayback() {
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

    /// The listening time left in the book from `time`, at the speed it plays at.
    func timeLeft(at time: TimeInterval) -> TimeInterval {
        max(getDuration() - time, 0) / Double(max(getPlaybackRate(), 0.1))
    }

    func setPlaybackRate(_ rate: Float) {
        rememberSpeed(rate)
        player?.setPlaybackRate(rate)
        playbackStateDidChange()
    }

    /// Defaults to the interval chosen in Settings, so every caller that has no interval of
    /// its own — mini player, widget, App Intents — follows the setting instead of a literal.
    func skipForward(_ interval: TimeInterval = ThemeManager.shared.skipForwardInterval.seconds) {
        player?.skipForward(interval)
        didSkip()
    }

    func skipBackward(_ interval: TimeInterval = ThemeManager.shared.skipBackInterval.seconds) {
        player?.skipBackward(interval)
        didSkip()
    }

    /// Playing, a skip is written on the next tick rather than at once: the button is often
    /// tapped several times in a row, and every write is an upload.
    private func didSkip() {
        jumps += 1
        hasPlayedToPosition = false
        lastProgressSave = .distantPast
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
        guard let index = chapters.currentIndex(at: now) else {
            seek(to: 0)
            return
        }
        let current = chapters[index]
        guard now - current.startTime <= 3 else {
            seek(to: current.startTime)
            return
        }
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
            if isLoading {
                pendingSeek = time
                pendingSeekIsUndoable = rememberOrigin
            }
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
        jumps += 1
        hasPlayedToPosition = false
        // A deliberate jump is worth writing straight away rather than waiting for the save timer.
        // Not playing, `playbackStateDidChange` does it.
        if playbackState == .playing { persistProgress() }
        playbackStateDidChange()
    }

    // MARK: - Now Playing Snapshot
    func publishPlaybackSnapshot(reloadTimeline: Bool = false) {
        NowPlayingSharedStore.write(
            book: currentAudiobook.map { NowPlayingBook(id: $0.id, title: $0.title, author: $0.author) },
            isPlaying: playbackState == .playing,
            currentTime: getCurrentTime(),
            duration: getDuration(),
            cover: currentAudiobook?.coverImageData,
            playbackRate: getPlaybackRate(),
            reloadsTimeline: reloadTimeline
        )
    }

    // MARK: - Utility Functions
}
