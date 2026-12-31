import Foundation
import MediaPlayer

// MARK: - What the system does
extension RecapPlayer {
    /// A call, or headphones pulled out. Returns whether it was the recap that had to stop.
    func interrupt(resumes: Bool) -> Bool {
        guard isActive else { return false }
        // Not a word was said yet: it would start in the middle of the call.
        guard state != .preparing else {
            end()
            return true
        }
        let goesOn = resumes && (state == .speaking || closing != nil)
        pause()
        wasInterrupted = goesOn
        return true
    }

    func interruptionEnded() {
        guard wasInterrupted else { return }
        wasInterrupted = false
        resume()
    }

    /// Laid over the audiobook's own entry on the lock screen while the recap is what plays.
    var nowPlayingInfo: [String: Any]? {
        guard isActive else { return nil }
        return [
            MPMediaItemPropertyTitle: NSLocalizedString("Previously…", comment: "The spoken recap of an audiobook, before it goes on"),
            MPMediaItemPropertyArtist: audiobook?.title ?? "",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: duration - timeLeft,
            MPNowPlayingInfoPropertyPlaybackRate: state == .speaking ? 1.0 : 0.0
        ]
    }
}
