import LibraryModels
import Foundation

/// One of the audiobooks to pick up, over the shelf: a lone book, or the collection a book in
/// progress belongs to — the listener is reading the series, not volume three.
enum ContinueReadingEntry: Identifiable {
    case book(AudiobookModel)
    case collection(CollectionGroup, current: AudiobookModel)

    var id: UUID {
        switch self {
        case .book(let book): return book.id
        case .collection(let group, _): return group.id
        }
    }

    /// The book that plays when the card is tapped.
    var book: AudiobookModel {
        switch self {
        case .book(let book): return book
        case .collection(_, let current): return current
        }
    }

    /// Books in progress, most recent first, each folded into its collection when it has one.
    /// A collection appears once, for the volume most recently played.
    static func build(
        books: [AudiobookModel],
        collections: [CollectionModel],
        orderedBooks: (CollectionModel) -> [AudiobookModel],
        limit: Int = 4
    ) -> [ContinueReadingEntry] {
        var entries: [ContinueReadingEntry] = []
        var seen: Set<UUID> = []
        let inProgress = books
            .filter { $0.currentPosition > 0 && !$0.isFinished }
            .sorted { $0.lastPlayed > $1.lastPlayed }
        for book in inProgress where entries.count < limit {
            guard let collection = collections.first(where: { $0.bookIDs.contains(book.id) }) else {
                entries.append(.book(book))
                continue
            }
            guard seen.insert(collection.id).inserted else { continue }
            entries.append(.collection(CollectionGroup(collection: collection, books: orderedBooks(collection)), current: book))
        }
        return entries
    }
}
