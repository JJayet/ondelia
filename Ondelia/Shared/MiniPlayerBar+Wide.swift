import LibraryModels
import SwiftUI

extension MiniPlayerBar {
    /// iPad and Mac: what is playing, the transport, how far into the audiobook it is, and what one
    /// changes without opening the player.
    var wideBar: some View {
        HStack(spacing: 16) {
            opener(spacing: 16) {
                cover(size: 40)
                titleAndDetails
                    .frame(minWidth: 120, idealWidth: 220, maxWidth: 220, alignment: .leading)
            }

            HStack(spacing: 4) {
                wideSkipButton(.backward)
                playButton
                wideSkipButton(.forward)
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
            opener(spacing: 12) {
                cover(size: 42)
                titleAndDetails.frame(maxWidth: .infinity, alignment: .leading)
            }
            wideSkipButton(.backward)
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
        .namesPlayButton(for: audio)
    }

    private func wideSkipButton(_ direction: SkipButton<EmptyView>.Direction) -> some View {
        skipButton(direction) { Image(systemName: $0).font(.system(size: 20, weight: .medium)) }
    }

    /// `icon` draws the symbol it is given, which says how far it goes.
    func skipButton(
        _ direction: SkipButton<EmptyView>.Direction, @ViewBuilder icon: (_ symbol: String) -> some View
    ) -> some View {
        let isBackward = direction == .backward
        let theme = ThemeManager.shared
        let interval = isBackward ? theme.skipBackInterval : theme.skipForwardInterval
        let symbol = "\(isBackward ? "gobackward" : "goforward").\(interval.rawValue)"
        let name = isBackward
            ? NSLocalizedString("Skip Backward", comment: "Skip backward accessibility label")
            : NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label")
        return Button {
            withHapticFeedback { isBackward ? audio.skipBackward() : audio.skipForward() }
        } label: {
            icon(symbol)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
        .accessibilityValue(interval.spelledOut)
        .accessibilityShowsLargeContentViewer { Label(name, systemImage: symbol) }
    }
}

extension View {
    /// What the mini player's play button says, in all its sizes.
    func namesPlayButton(for audio: GlobalAudioManager) -> some View {
        accessibilityLabel(PlayPauseIcon.label(for: audio.playbackState))
            .accessibilityValue(audio.waitNotice)
            .accessibilityShowsLargeContentViewer { PlayPauseIcon.largeLabel(for: audio.playbackState) }
            .accessibilityIdentifier(AccessibilityIdentifiers.MiniPlayer.playPauseButton)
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
