import AudiobookShelfClient
import Foundation

/// A server's series or collection, which the Librarian may offer whole.
struct ShelfCollection: Identifiable, Hashable, Sendable {
    /// The server's.
    let id: String
    let name: String
    /// Those the shelf has, in the collection's order, as `ShelfBook.id`.
    var books: [String] = []
    var author: String?
    var bookCount = 0
    var duration: TimeInterval = 0
}

extension LibrarianShelf {
    /// Those that can be offered whole: not in `offered`, and with something to hear besides what is playing.
    func openCollections(offered: Set<String>) -> [ShelfCollection] {
        let left = Set(books.filter { $0.progress != .finished && $0.id != currentID }.map(\.id))
        return collections.filter { !offered.contains($0.id) && $0.books.contains(where: left.contains) }
    }

    /// The shown servers' series and collections of more than one audiobook.
    @MainActor
    static func currentCollections() -> [ShelfCollection] {
        let catalog = AudiobookShelfCatalog.shared
        guard catalog.isActive else { return [] }
        let linked = AudiobookShelfService.shared.libraryBooks
        // Collections first: somebody chose what is in them.
        return (catalog.collectionsByName + catalog.seriesByName).compactMap { group in
            let items = group.books ?? []
            guard items.count > 1 else { return nil }
            return ShelfCollection(
                id: group.id, name: group.name, books: items.map { linked[$0.id]?.id.uuidString ?? $0.id },
                author: Set(items.map(\.author)).count == 1 ? items[0].author : nil,
                bookCount: items.count, duration: items.reduce(0) { $0 + ($1.media.duration ?? 0) }
            )
        }
    }
}

extension AudiobookShelfCatalog {
    func group(_ id: String) -> AudiobookShelfAPI.Series? { isActive ? groups.first { $0.id == id } : nil }

    /// The series and collections of more than one audiobook that hold this one.
    func groups(holding book: ShelfBook) -> [AudiobookShelfAPI.Series] {
        guard isActive else { return [] }
        let owned = UUID(uuidString: book.id).flatMap { id in AudiobookManager.shared.audiobooks.first { $0.id == id } }
        let item = owned.flatMap { service.itemID(for: $0) } ?? book.id
        return (collectionsByName + seriesByName).filter { group in
            guard let books = group.books, books.count > 1 else { return false }
            return books.contains { $0.id == item }
        }
    }
}
