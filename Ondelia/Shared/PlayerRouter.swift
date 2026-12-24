import Foundation
import LibraryModels
import SwiftUI

@MainActor
@Observable
final class PlayerRouter {
    struct PlayerPresentation: Identifiable, Equatable {
        let id: UUID
    }

    // Present by stable ID to avoid SwiftUI sheet re-present loops when the model mutates
    var presented: PlayerPresentation?

    /// Set by the tab view in regular width: the player is the Now Playing pane there, so
    /// presenting means selecting that tab rather than covering the screen.
    var showPane: (() -> Void)?

    /// Play buttons on screen for the audiobook loaded. While there is one, the phone's mini
    /// player would only repeat it.
    private var standIns: Set<UUID> = []
    var hidesMiniPlayer: Bool { !standIns.isEmpty }

    func setStandIn(_ id: UUID, _ isShown: Bool) {
        // Read first: writing the same set again would still redraw the tabs.
        if isShown, !standIns.contains(id) { standIns.insert(id) }
        if !isShown, standIns.contains(id) { standIns.remove(id) }
    }

    /// The audiobook whose page the Library is asked to push; it clears this once done.
    var requestedPage: AudiobookModel?

    /// Closes the player on the audiobook's page.
    func openPage(of audiobook: AudiobookModel) {
        presented = nil
        requestedPage = audiobook
    }

    func present(_ audiobook: AudiobookModel) {
        if let showPane {
            showPane()
        } else {
            presented = PlayerPresentation(id: audiobook.id)
        }
    }
}

extension EnvironmentValues {
    @Entry var playerRouter: PlayerRouter?
}

extension View {
    /// On a play button inside a scroll view: keeps the mini player away while the button is on
    /// screen and `isActive`, that is, while it is about the audiobook loaded.
    func standsInForMiniPlayer(_ isActive: Bool) -> some View {
        modifier(MiniPlayerStandIn(isActive: isActive))
    }
}

private struct MiniPlayerStandIn: ViewModifier {
    let isActive: Bool
    @State private var id = UUID()
    @State private var isVisible = false
    @Environment(\.playerRouter) private var router
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.3) { isVisible = $0 }
            // In regular width the bar is the transport of the player's pane.
            .onChange(of: isActive && isVisible && horizontalSizeClass != .regular, initial: true) { _, isShown in
                router?.setStandIn(id, isShown)
            }
            .onAppear { router?.setStandIn(id, isActive && isVisible && horizontalSizeClass != .regular) }
            // A screen pushed over this one, or another tab.
            .onDisappear { router?.setStandIn(id, false) }
    }
}
