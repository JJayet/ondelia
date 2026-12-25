import LibraryModels
import SwiftUI

// MARK: - The phone's player, under the transport
extension PlayerView {
    // MARK: Actions

    /// Speed, sleep timer, AirPlay, and the rest behind "···".
    var compactActions: some View {
        HStack(spacing: 0) {
            SpeedMenu(style: .bare).equatable()
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.speedControl)

            SleepTimerMenu(style: .bare).equatable()

            RoutePickerButton(isBare: true).frame(maxWidth: .infinity)

            PlayerMoreMenu(
                audiobook: audiobook, showsBookmarks: $showingBookmarks, showsTranscript: $showingTranscription
            )
            .equatable()
        }
    }
}
