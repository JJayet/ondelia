import SwiftUI

/// Pulling down reads the Library and the servers' audiobooks again. Each list has it for itself:
/// on the stack, every screen opened from there had it too, and pulling an audiobook's page down
/// looked like reloading that audiobook.
struct LibraryRefresh: ViewModifier {
    func body(content: Content) -> some View {
        content.refreshable {
            withAnimation(.easeInOut(duration: 0.5)) {
                AudiobookManager.shared.fetchAudiobooks()
            }
            await AudiobookShelfCatalog.shared.refresh(force: true)
            await WantedBooks.shared.syncHardcover(force: true)
        }
    }
}
