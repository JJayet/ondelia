import LibraryModels
import SwiftUI

/// A chapter or a bookmark tapped by mistake on the audiobook's page: the way back, for as long as the
/// player offers it too. See `PlayerSlot`.
struct UndoSeekRow: View {
    let audiobook: AudiobookModel
    private let audio = GlobalAudioManager.shared

    var body: some View {
        // Credits that playback skipped by itself are the player's to tell.
        if audio.currentAudiobook?.id == audiobook.id, audio.skippedCredits == nil, let origin = audio.undoSeekOrigin {
            BookPageRow(
                title: String(
                    format: NSLocalizedString("Back to %@", comment: "Player: undo the last seek, with the position it left"),
                    origin.clockFormatted
                ),
                symbol: "arrow.uturn.backward"
            ) { audio.undoLastSeek() }
                .accessibilityIdentifier(AccessibilityIdentifiers.Library.undoSeekRow)
        }
    }
}
