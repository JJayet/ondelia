import LibraryModels
import SwiftUI

// MARK: - Under the transport
extension PlayerView {
    /// Speed, sleep timer, AirPlay, and the rest behind "···". The bookmarks are in there unless they
    /// are already beside the player, and so is the text.
    func actions(hasPanel: Bool) -> some View {
        HStack(spacing: 0) {
            SpeedMenu(style: .bare).equatable()
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.speedControl)

            SleepTimerMenu(style: .bare).equatable()

            RoutePickerButton().frame(maxWidth: .infinity)

            PlayerMoreMenu(
                audiobook: audiobook,
                showsBookmarks: hasPanel ? nil : $showingBookmarks,
                readsAlong: hasPanel ? nil : Binding(get: { readsAlong }, set: { read($0) }),
                onRecap: openRecap
            )
            .equatable()
        }
    }
}
