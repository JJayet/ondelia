import AppIntents
import NowPlayingShared
import SwiftUI
import WidgetKit

/// Play/pause from Control Center, the Lock Screen and the Action button.
///
/// The toggle reflects the snapshot the app writes to the shared app group. Its intent is shared
/// with the app, which is where the system performs it: see `AudiobookPlaybackIntents`.
struct PlaybackControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: NowPlayingSharedStore.controlKind,
            provider: PlaybackStateProvider()
        ) { state in
            ControlWidgetToggle(
                isOn: state.isPlaying,
                action: TogglePlaybackControlIntent()
            ) {
                // The title doubles as the accessibility label, so it names the book when
                // there is one rather than saying "Audiobook" to a screen reader.
                Label(
                    state.title ?? NSLocalizedString("Audiobook", comment: "Control widget fallback title"),
                    systemImage: state.isPlaying ? "pause.fill" : "play.fill"
                )
            } valueLabel: { isPlaying in
                Text(isPlaying
                     ? NSLocalizedString("Playing", comment: "Control widget state")
                     : NSLocalizedString("Paused", comment: "Control widget state"))
            }
        }
        .displayName("Play/Pause")
        .description("Toggle playback")
    }
}

/// What the control needs to render: whether audio is running, and what is playing.
struct PlaybackControlState {
    let isPlaying: Bool
    let title: String?
}

struct PlaybackStateProvider: ControlValueProvider {
    /// Shown in the controls gallery, where there is no live state to read.
    let previewValue = PlaybackControlState(isPlaying: false, title: nil)

    func currentValue() async throws -> PlaybackControlState {
        let snapshot = NowPlayingSharedStore.read()
        return PlaybackControlState(
            isPlaying: snapshot.isPlaying,
            title: snapshot.title?.isEmpty == false ? snapshot.title : nil
        )
    }
}
