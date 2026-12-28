import LibraryModels
import SwiftUI

// MARK: - The mini player on the tab bar

extension MainTabView {
    @ViewBuilder
    var themedTabs: some View {
        // Accessory modifier reserves an empty bar even with no content, so apply it only when
        // there is a mini player to put in it — a stopped book leaves one behind. Around the
        // fold the system would centre it on the crease; `FoldSplit` docks it instead.
        let showsMiniPlayer = globalAudioManager.showMiniPlayer && !isFoldSplit
        if #available(iOS 26.1, *) {
            // The page of the story so far has its own controls while the voice speaks.
            tabs.tabViewBottomAccessory(isEnabled: showsMiniPlayer && !RecapPlayer.shared.isInPage) { miniPlayer }
        } else if showsMiniPlayer {
            // 26.0 cannot switch the bar off, so the tabs are built again as it comes and goes.
            tabs.tabViewBottomAccessory { miniPlayer }
        } else {
            tabs
        }
    }

    @ViewBuilder
    private var miniPlayer: some View {
        if let book = globalAudioManager.currentAudiobook {
            MiniPlayerBar(morph: playerRouter.morph)
                .onTapGesture { withHapticFeedback { playerRouter.present(book) } }
                // The tap gesture is invisible to VoiceOver, which reaches the bar as a
                // container of buttons and would otherwise have no way to expand it.
                .accessibilityAction(
                    named: Text(NSLocalizedString("Open Player", comment: "Accessibility action: expand the mini player"))
                ) {
                    playerRouter.present(book)
                }
        }
    }
}
