import LibraryModels
import SwiftUI

extension View {
    /// Covers this screen with the recap while one is being played that the listener did not open the page of: from
    /// headphones, a car, the lock screen, or once more from the player. On the tabs, and on the player, which is over
    /// them.
    func presentsRecap(over router: PlayerRouter?, isPlayer: Bool = false) -> some View {
        modifier(RecapPresenter(router: router, isPlayer: isPlayer))
    }
}

private struct RecapPresenter: ViewModifier {
    let router: PlayerRouter?
    let isPlayer: Bool
    private let player = RecapPlayer.shared

    private var shown: Binding<AudiobookModel?> {
        Binding {
            player.isInPage || (!isPlayer && router?.presented != nil) ? nil : player.audiobook
        } set: { book in
            if book == nil, player.audiobook != nil, !player.isInPage { player.end() }
        }
    }

    func body(content: Content) -> some View {
        content.fullScreenCover(item: shown) {
            // The audiobook goes on: in its player, unless the listener closed the recap.
            if !isPlayer, player.wentOn, let audiobook = GlobalAudioManager.shared.currentAudiobook {
                router?.present(audiobook)
            }
        } content: { audiobook in
            NavigationStack { RecapPage(audiobook: audiobook, length: player.length, speaks: false, isCover: true) }
        }
    }
}
