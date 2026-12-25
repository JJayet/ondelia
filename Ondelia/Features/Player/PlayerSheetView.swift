import LibraryModels
import SwiftData
import SwiftUI

/// The player for a stored audiobook, read at once: the cover has to be in its place for the mini
/// player's to fly to it.
struct PlayerSheetView: View {
    @State private var book: AudiobookModel?

    init(bookID: UUID) {
        _book = State(initialValue: Self.book(bookID))
    }

    var body: some View {
        if let book {
            PlayerView(openedBook: book)
        } else {
            VStack(spacing: 12) {
                ProgressView()
                Text(NSLocalizedString("Loading…", comment: "Loading player content"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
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
