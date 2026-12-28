import SwiftUI

/// What a play button shows for the state playback is in: pause while it plays, a spinner while
/// it waits for the book or for the network, and an arrow to try again after it failed.
struct PlayPauseIcon: View {
    /// The spinner's colour, where the button is filled.
    var tint: Color?
    private let audio = GlobalAudioManager.shared

    static func symbol(for state: GlobalAudioManager.PlaybackState) -> String {
        switch state {
        case .playing: "pause.fill"
        case .failed: "arrow.clockwise"
        case .stopped, .loading, .paused: "play.fill"
        }
    }

    static func label(for state: GlobalAudioManager.PlaybackState) -> String {
        switch state {
        case .playing: NSLocalizedString("Pause", comment: "Pause playback")
        case .failed: NSLocalizedString("Try Again", comment: "Retry button")
        case .stopped, .loading, .paused: NSLocalizedString("Play", comment: "Play playback")
        }
    }

    var body: some View {
        if audio.playbackState == .loading || audio.isBuffering {
            ProgressView().tint(tint)
        } else {
            let symbol = Self.symbol(for: audio.playbackState)
            Image(systemName: symbol)
                .contentTransition(.symbolEffect(.replace))
                .animation(.default, value: symbol)
        }
    }
}

extension GlobalAudioManager {
    /// Said in place of the author when the book cannot play on, which nothing else explains.
    var playbackNotice: String? {
        playbackState == .failed
            ? NSLocalizedString("Playback stopped unexpectedly", comment: "Player: the audio could not be read any further")
            : nil
    }
}
