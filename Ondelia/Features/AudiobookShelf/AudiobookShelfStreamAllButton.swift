import AudiobookShelfClient
import LibraryModels
import SwiftUI

/// Plays what is left of a server series, or of a Collection with audiobooks on a server, one after the other, and
/// downloads none of them. On its page, and in its menus.
struct AudiobookShelfStreamAllButton: View {
    /// Starts it, and says which audiobook plays.
    let play: @MainActor () async -> AudiobookModel?
    @State private var isOpening = false
    @Environment(\.playerRouter) private var playerRouter

    init(series: AudiobookShelfAPI.Series) { play = { await series.playInARow() } }

    init(group: CollectionGroup) { play = { await group.playInARow() } }

    var body: some View {
        Button {
            withHapticFeedback(.medium) {}
            Task {
                // The first one joins the Library before it plays.
                isOpening = true
                defer { isOpening = false }
                if let book = await play() { playerRouter?.present(book) }
            }
        } label: {
            Label(
                NSLocalizedString("Stream All", comment: "Server series or collection: play all its books in a row, without downloading them"),
                systemImage: "play.fill"
            )
        }
        .disabled(isOpening)
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.streamAllButton)
    }
}
