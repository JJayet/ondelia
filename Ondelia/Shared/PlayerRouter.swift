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

    /// What flies between the mini player and the player as it opens and closes.
    @ObservationIgnored let morph = PlayerMorph()

    enum Page: Equatable {
        case book(AudiobookModel), collection(CollectionModel), upNext, librarian
    }

    /// The page the tabs are asked to show; whichever shows it clears this.
    var requestedPage: Page?

    /// iPad and Mac have a page for Up Next. A phone, iPhone Duo open or closed too, shows it as a sheet
    /// over whichever screen asked for it.
    var hasUpNextPage = false

    /// Closes the player on the audiobook's page.
    func openPage(of audiobook: AudiobookModel) {
        presented = nil
        requestedPage = .book(audiobook)
    }

    func openPage(of collection: CollectionModel) {
        presented = nil
        requestedPage = .collection(collection)
    }

    /// Closes the player on Up Next, where that is a page.
    func openUpNext() {
        presented = nil
        requestedPage = .upNext
    }

    func openLibrarian() {
        presented = nil
        requestedPage = .librarian
    }

    func present(_ audiobook: AudiobookModel) {
        presented = PlayerPresentation(id: audiobook.id)
    }
}

extension EnvironmentValues {
    @Entry var playerRouter: PlayerRouter?
}
