import LibraryModels
import SwiftUI

// MARK: - Under the transport
extension PlayerView {
    /// Speed, sleep timer, AirPlay, and the rest behind "···". The bookmarks are in there unless they
    /// are already beside the player.
    func actions(showsBookmarks: Bool) -> some View {
        HStack(spacing: 0) {
            SpeedMenu(style: .bare).equatable()
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.speedControl)

            SleepTimerMenu(style: .bare).equatable()

            RoutePickerButton().frame(maxWidth: .infinity)

            PlayerMoreMenu(
                audiobook: audiobook,
                showsBookmarks: showsBookmarks ? $showingBookmarks : nil,
                showsTranscript: $showingTranscription
            )
            .equatable()
        }
    }
}
