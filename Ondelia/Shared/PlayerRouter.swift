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
