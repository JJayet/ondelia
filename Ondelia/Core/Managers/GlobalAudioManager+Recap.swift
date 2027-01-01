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
        // Still loading, it would start over the voice too.
        if isPlaying() || pendingAutoplay { pausePlayback() }
        loadAudiobook(audiobook)
    }

    /// Nobody reads one thing while hearing another: the audiobook waits while the summary covers the player.
    func setAside() {
        let goesOn = isPlaying() || pendingAutoplay
        if goesOn { pausePlayback() }
        (isSetAside, isCovered) = (goesOn, true)
    }

    /// The summary closed. A pause meanwhile, from headphones or from pulling them out, is there to stay.
    func takeUpAgain() {
        isCovered = false
        guard isSetAside else { return }
        // A call came meanwhile: it goes on after that.
        if isInterrupted { (isSetAside, wasPlayingBeforeInterruption) = (false, true) } else { resumePlayback() }
    }

    /// Silent, and to go on by itself: after a call, or once the summary closes.
    var isWaiting: Bool { isSetAside || wasPlayingBeforeInterruption }

    func remotePlay() {
        // Over the recap, which would go on with it.
        PassagePlayer.shared.stop(goesOn: false)
        if recap.isActive { recap.resume() } else if !recap.startsInstead(of: currentAudiobook) { resumePlayback() }
    }

    func remotePause() {
        isSetAside = false
        PassagePlayer.shared.stop(goesOn: false)
        guard recap.isActive else { return pausePlayback() }
        // Not a word was said yet: it would start after the listener asked for silence.
        if recap.state == .preparing { recap.end() } else { recap.pause() }
    }

    func remoteToggle() {
        // Paused behind the passage or the recap, which is what the listener hears.
        if PassagePlayer.shared.passage != nil {
            (isSetAside, wasPlayingBeforeInterruption) = (false, false)
            return PassagePlayer.shared.stop(goesOn: false)
        }
        if recap.isActive {
            recap.state == .speaking ? remotePause() : recap.toggle()
        } else if isPlaying() {
            pausePlayback()
        } else {
            remotePlay()
        }
    }

    func remoteTrackButton(_ button: TrackButton) {
        switch button {
        case .next where recap.isActive: recap.goOnWithBook()
        case .previous where recap.isActive:
            PassagePlayer.shared.stop(goesOn: false)
            recap.back()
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
