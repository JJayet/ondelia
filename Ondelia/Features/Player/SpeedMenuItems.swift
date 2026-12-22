import SwiftUI

/// The speeds, the same list wherever the speed is tapped: small steps on top, which leave the
/// menu open, then the usual ones.
struct SpeedMenuItems: View {
    private let audioManager = GlobalAudioManager.shared

    var body: some View {
        let current = audioManager.getPlaybackRate()
        ControlGroup {
            stepButton(-1, title: NSLocalizedString("Slower", comment: "Speed menu: a little slower"), systemImage: "minus")
                .disabled(current <= PlaybackSpeed.range.lowerBound)
            stepButton(1, title: NSLocalizedString("Faster", comment: "Speed menu: a little faster"), systemImage: "plus")
                .disabled(current >= PlaybackSpeed.range.upperBound)
        }
        .menuActionDismissBehavior(.disabled)

        ForEach(PlaybackSpeed.choices(including: current), id: \.self) { speed in
            let isSelected = PlaybackSpeed.isSame(speed, current)
            Button {
                withHapticFeedback { audioManager.setPlaybackRate(speed) }
            } label: {
                if isSelected {
                    Label(PlaybackSpeed.displayName(speed), systemImage: "checkmark")
                } else {
                    Text(PlaybackSpeed.displayName(speed))
                }
            }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private func stepButton(_ step: Int, title: String, systemImage: String) -> some View {
        Button {
            withHapticFeedback {
                audioManager.setPlaybackRate(PlaybackSpeed.stepped(audioManager.getPlaybackRate(), by: step))
            }
        } label: {
            Label(title, systemImage: systemImage)
        }
    }
}
