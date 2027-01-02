import SwiftUI

/// Where one of the player's menus is, which is what its button looks like.
///
/// The menus take this and nothing that moves with playback, and are used with `.equatable()`:
/// one that is built again while it is open fades its rows out and in.
enum PlayerMenuStyle {
    /// Under the player's transport, with nothing around it.
    case bare
    /// In the wide mini player.
    case miniPlayer
}

extension View {
    /// What the player's menus have in common: untinted, as the buttons beside them, and felt.
    func playerMenu(_ style: PlayerMenuStyle) -> some View {
        buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} }, isEnabled: style != .miniPlayer)
    }

    /// A menu's words in the mini player: on a plain fill, for the bar is glass already.
    func miniPlayerPill() -> some View {
        scaledFont(13, weight: .semibold)
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
            .background(Color.quietFill, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}
