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

    /// What flies between the mini player and the player as it opens and closes.
    @ObservationIgnored let morph = PlayerMorph()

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
