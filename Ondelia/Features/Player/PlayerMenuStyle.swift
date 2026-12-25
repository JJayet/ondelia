import SwiftUI

/// Where one of the player's menus is, which is what its button looks like.
///
/// The menus take this and nothing that moves with playback, and are used with `.equatable()`:
/// the screens they are on run at every playback tick, and a menu that is built again while it
/// is open fades its rows out and in.
enum PlayerMenuStyle {
    /// Under the phone player's transport, with nothing around it.
    case bare
    /// A wide glass chip, on the players of the larger screens.
    case chip
    /// In the wide MiniPlayer.
    case miniPlayer
}

/// One of the wide glass chips under the larger players' panel.
struct PlayerChip: View {
    let systemImage: String
    var trailing: String?
    var tinted = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
            if let trailing {
                Text(trailing)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(tinted ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        .frame(maxWidth: .infinity)
        .glassPill(height: 44, tinted: tinted)
    }
}

extension View {
    /// What the player's menus have in common: untinted, as the buttons beside them, and felt.
    func playerMenu(_ style: PlayerMenuStyle) -> some View {
        buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} }, isEnabled: style != .miniPlayer)
    }
}
