import LibraryModels
import SwiftData
import SwiftUI

/// The player for a stored audiobook, read at once: the cover has to be in its place for the mini
/// player's to fly to it.
struct PlayerSheetView: View {
    @State private var book: AudiobookModel?
    @Environment(\.playerRouter) private var playerRouter

    init(bookID: UUID) {
        _book = State(initialValue: Self.book(bookID))
    }

    var body: some View {
        if let book {
            PlayerView(openedBook: book)
        } else {
            missing
        }
    }

    /// Deleted from another device, say, since what led here was drawn.
    private var missing: some View {
        ContentUnavailableView {
            Label(NSLocalizedString("Couldn't Play", comment: "AudiobookShelf: streaming failed title"), systemImage: "book.closed")
        } description: {
            Text(NSLocalizedString("This audiobook is no longer in your Library.", comment: "Player: the audiobook to open was deleted"))
                .foregroundStyle(Color.quietText)
        } actions: {
            Button(NSLocalizedString("Close", comment: "Close button")) { withHapticFeedback { playerRouter?.presented = nil } }
                .buttonStyle(.capsule(.quiet))
                .frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PageBackground())
    }

    private static func book(_ id: UUID) -> AudiobookModel? {
        let descriptor = FetchDescriptor<AudiobookModel>(predicate: #Predicate { $0.id == id })
        do {
            return try SwiftDataController.shared.context.fetch(descriptor).first
        } catch {
            Log.ui.error("❌ PlayerSheetView: Failed to fetch audiobook by ID: \(error)")
            return nil
        }
    }
}
