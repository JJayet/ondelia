import Foundation
import LibraryModels
import MediaPlayer

/// What plays the audiobook around its recap: `GlobalAudioManager`, or a stand-in under test.
@MainActor
protocol RecapStage: AnyObject {
    var currentAudiobook: AudiobookModel? { get }
    /// Opens `audiobook` where it is, silent.
    func openForRecap(_ audiobook: AudiobookModel)
    func activateAudioSession() async
    func startPlaybackAfterOpeningBook()
    /// The recap started, stopped or moved on.
    func recapDidChange()
}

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

    /// How much of the sentence being said was.
    var fraction: Double {
        guard let recap, recap.sentences.indices.contains(index) else { return 0 }
        return isWaiting ? 1 : Double(spoken) / Double(max(recap.sentences[index].utf16.count, 1))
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
