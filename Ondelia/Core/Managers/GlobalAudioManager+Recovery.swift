import Foundation
import LibraryModels

// MARK: - When playback fails
extension GlobalAudioManager {
    /// The file turned out to be unplayable once AVFoundation actually read it, or a stream
    /// broke off. Stop claiming it is playing: the lock screen keys off the state.
    ///
    /// A streamed book first tries once by itself. Its server forgets a playback session when
    /// it restarts or after a day and a half, and a new one is all that takes.
    func handlePlaybackFailed() {
        Log.audio.error("❌ GlobalAudioManager: Playback failed")
        playbackState = .failed
        playbackStateDidChange()
        guard let audiobook = currentAudiobook, AudiobookShelfService.shared.canStream(audiobook),
              Self.mayRecover(lastRecovery: lastRecovery) else { return announceFailure() }
        lastRecovery = Date()
        retryPlayback()
    }

    /// What the player shows in place of the time left.
    func announceFailure() {
        if let playbackNotice { announce(playbackNotice) }
    }

    /// Pure: whether a streamed book that just failed may try again without being asked.
    static func mayRecover(lastRecovery: Date?, now: Date = Date()) -> Bool {
        guard let lastRecovery else { return true }
        return now.timeIntervalSince(lastRecovery) > 60
    }

    /// Opens the book that failed again, from its files or a new session on its server, and
    /// plays on where it stopped. The item that failed never plays again by itself.
    func retryPlayback() {
        guard let audiobook = currentAudiobook, !isLoading else { return }
        teardownPlayer()
        loadAudiobook(audiobook)
        pendingAutoplay = true
    }
}
