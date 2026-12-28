import Foundation
import LibraryModels
import MediaPlayer

// MARK: - "Previously…"
//
// While a recap is being read, the buttons outside the app drive it, not the audiobook behind it.
extension GlobalAudioManager: RecapStage {
    private var recap: RecapPlayer { .shared }

    func openForRecap(_ audiobook: AudiobookModel) {
        PassagePlayer.shared.stop(goesOn: false)
        // Asked for through Siri, which interrupts the audiobook: it would go on over the voice.
        wasPlayingBeforeInterruption = false
        if isPlaying() { pausePlayback() }
        loadAudiobook(audiobook)
    }

    func remotePlay() {
        if recap.isActive { recap.resume() } else if !recap.startsInstead(of: currentAudiobook) { resumePlayback() }
    }

    func remotePause() {
        PassagePlayer.shared.stop(goesOn: false)
        if recap.isActive { recap.pause() } else { pausePlayback() }
    }

    func remoteToggle() {
        // Paused behind the passage, which is what the listener hears.
        if PassagePlayer.shared.passage != nil { return PassagePlayer.shared.stop(goesOn: false) }
        if recap.isActive { recap.toggle() } else if isPlaying() { pausePlayback() } else { remotePlay() }
    }

    func remoteTrackButton(_ button: TrackButton) {
        switch button {
        case .next where recap.isActive: recap.goOnWithBook()
        case .previous where recap.isActive: recap.back()
        case .previous where recap.isPreviousTrack: recap.replay()
        default: trackButtonPressed(button)
        }
    }

    /// It started, stopped or moved on: the lock screen follows.
    func recapDidChange() {
        // Next and previous show where the skips by seconds are otherwise.
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.isEnabled = !recap.isActive
        center.skipBackwardCommand.isEnabled = !recap.isActive
        if recap.isActive {
            center.changePlaybackPositionCommand.isEnabled = false
        } else {
            applyRemoteScrubbing()
            if let currentAudiobook, player != nil { setupNowPlayingInfo(for: currentAudiobook) }
        }
        updateNowPlayingInfo()
    }
}
