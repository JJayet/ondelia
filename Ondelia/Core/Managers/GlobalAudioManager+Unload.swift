import Foundation

// MARK: - Letting go of the book

extension GlobalAudioManager {
    /// Drops everything pointing at the book — used when it is deleted from the library.
    func unload() {
        RecapPlayer.shared.end()
        logListening()
        PlaybackCheckpoint.clear()
        unsavedPosition = nil
        loadTask?.cancel()
        stopProgressPersistence()
        cancelSleepTimer()
        clearUndoSeek()
        teardownPlayer()
        currentAudiobook = nil
        pendingAutoplay = false
        isSetAside = false
        pendingSeek = nil
        isLoading = false
        isReady = false
        playbackState = .stopped
        clearNowPlayingInfo()
        publishPlaybackSnapshot(reloadTimeline: true)
    }

    /// Opens the current book again where it is, playing on if it was: its audio moved, as when
    /// a streamed book finishes downloading.
    func reloadCurrentBook() {
        guard let audiobook = currentAudiobook, player != nil, !isLoading else { return }
        let wasPlaying = isPlaying()
        persistProgress()
        teardownPlayer()
        // Paused, it leaves other apps' audio alone until the listener plays it.
        loadAudiobook(audiobook, activatesSession: wasPlaying)
        if wasPlaying { startPlaybackAfterOpeningBook() }
    }

    func teardownPlayer() {
        guard let player else { return }
        player.tearDown()
        self.player = nil
    }
}
