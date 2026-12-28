import LibraryModels
import SwiftUI

extension MiniPlayerBar {
    /// iPad and Mac: what is playing, the transport, how far into the audiobook it is, and what one
    /// changes without opening the player.
    var wideBar: some View {
        HStack(spacing: 16) {
            cover(size: 40)
            titleAndDetails
                .frame(minWidth: 120, idealWidth: 220, maxWidth: 220, alignment: .leading)

            HStack(spacing: 4) {
                skipButton(.backward)
                playButton
                skipButton(.forward)
            }

            ProgressLine(value: book?.latestProgress ?? 0, height: 5)
                .frame(minWidth: 40, maxWidth: .infinity)
                .layoutPriority(-1)
                .accessibilityHidden(true)

            SpeedMenu(style: .miniPlayer).equatable()

            // A Mac's keys change every sound at once.
            if Platform.isMac {
                VolumeSlider()
            } else {
                SleepTimerMenu(style: .miniPlayer).equatable()
            }
        }
        .padding(.horizontal, 14)
    }

    /// The row of the left half on iPhone Duo, half a screen wide.
    var dockedBar: some View {
        HStack(spacing: 4) {
            cover(size: 42)
            titleAndDetails
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8)
            skipButton(.backward)
            playButton
        }
        .padding(.leading, 9)
        .padding(.trailing, 7)
    }

    private var playButton: some View {
        Button {
            if audio.playbackState != .loading {
                withHapticFeedback(.medium) { audio.togglePlayback() }
            }
        } label: {
            PlayPauseIcon(tint: .onAccent)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Color.onAccent)
                .frame(width: 46, height: 46)
                .background(.tint, in: Circle())
        }
        .accessibilityLabel(PlayPauseIcon.label(for: audio.playbackState))
        .accessibilityIdentifier(AccessibilityIdentifiers.MiniPlayer.playPauseButton)
    }

    private func skipButton(_ direction: SkipButton<EmptyView>.Direction) -> some View {
        let isBackward = direction == .backward
        let theme = ThemeManager.shared
        let seconds = (isBackward ? theme.skipBackInterval : theme.skipForwardInterval).rawValue
        return Button {
            withHapticFeedback { isBackward ? audio.skipBackward() : audio.skipForward() }
        } label: {
            Image(systemName: "\(isBackward ? "gobackward" : "goforward").\(seconds)")
                .font(.system(size: 20, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(isBackward
            ? NSLocalizedString("Skip Backward", comment: "Skip backward accessibility label")
            : NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label"))
    }
}

/// How loud Ondelia is, apart from the Mac's own volume.
private struct VolumeSlider: View {
    private let audio = GlobalAudioManager.shared

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.wave.2.fill", variableValue: audio.volume)
                .font(.system(size: 14, weight: .medium))
                .accessibilityHidden(true)
            Slider(value: Binding(get: { audio.volume }, set: { audio.volume = $0 }), in: 0...1)
                .controlSize(.small)
                .frame(width: 92)
                .accessibilityLabel(NSLocalizedString("Volume", comment: "Mac: how loud the audiobook plays"))
        }
    }
}
