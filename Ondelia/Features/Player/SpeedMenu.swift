import SwiftUI

/// The playback speed, and the menu that changes it. Used with `.equatable()`: see `PlayerMenuStyle`.
struct SpeedMenu: View, Equatable {
    let style: PlayerMenuStyle

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.style == rhs.style }

    var body: some View {
        // The speed, unlike the position, is only read when it changes.
        let speed = PlaybackSpeed.displayName(GlobalAudioManager.shared.getPlaybackRate())
        Menu {
            SpeedMenuItems()
        } label: {
            label(speed)
        }
        .playerMenu(style)
        .accessibilityLabel(NSLocalizedString("Playback speed", comment: "Playback speed accessibility label"))
        // The button's own text is the rate; without this the label alone reaches VoiceOver.
        .accessibilityValue(speed)
    }

    @ViewBuilder
    private func label(_ speed: String) -> some View {
        switch style {
        case .bare:
            Text(speed)
                .scaledFont(16, weight: .semibold)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        case .chip:
            Text(speed)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .glassPill(height: 44)
        case .miniPlayer:
            Text(speed)
                .monospacedDigit()
                .glassPill(height: 36)
        }
    }
}
