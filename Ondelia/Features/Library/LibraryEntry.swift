import AudiobookShelfClient
import Foundation
import LibraryModels

/// One line of the Library list: a Library audiobook, or a server audiobook that has not
/// joined yet (ADR 0002).
enum LibraryEntry: Identifiable {
    case book(AudiobookModel)
    case server(AudiobookShelfAPI.Item)

    var id: String {
        switch self {
        case .book(let book): book.id.uuidString
        case .server(let item): "server-\(item.id)"
        }
    }

    var book: AudiobookModel? {
        if case .book(let book) = self { book } else { nil }
    }

    var cover: CollectionCovers.Source {
        switch self {
        case .book(let book): .book(book)
        case .server(let item): .server(item.id)
        }
    }

    var duration: TimeInterval {
        switch self {
        case .book(let book): book.duration
        case .server(let item): item.media.duration ?? 0
        }
    }

    var narrator: String {
        switch self {
        case .book(let book): book.narrator ?? ""
        case .server(let item): item.narrator ?? ""
        }
    }

    var title: String {
        switch self {
        case .book(let book): book.title ?? ""
        case .server(let item): item.title
        }
    }

    var author: String {
        switch self {
        case .book(let book): book.author ?? ""
        case .server(let item): item.author ?? ""
        }
    }

    private var dateAdded: Date {
        switch self {
        case .book(let book): book.dateAdded
        case .server(let item): item.dateAdded
        }
    }

    /// `books`, already in `sort` order, with `server` woven in. `server` comes sorted too, as
    /// `AudiobookShelfCatalog.Sorted.items(for: sort)` hands it over, so this is one linear
    /// pass. Server audiobooks have never been played, so under recently played and progress
    /// they come last, by title; the other orders interleave them. The books keep exactly the
    /// order they came in.
    static func merged(
        _ books: [AudiobookModel],
        _ server: [AudiobookShelfAPI.Item],
        by sort: LibraryView.SortOption
    ) -> [LibraryEntry] {
        let left = books.map(LibraryEntry.book)
        let order: (LibraryEntry, LibraryEntry) -> Bool
        switch sort {
        case .lastPlayed, .progress, .title:
            order = byTitle
        case .author:
            order = { lhs, rhs in
                let names = lhs.author.localizedStandardCompare(rhs.author)
                return names == .orderedSame ? byTitle(lhs, rhs) : names == .orderedAscending
            }
        case .dateAdded:
            order = { lhs, rhs in lhs.dateAdded == rhs.dateAdded ? byTitle(lhs, rhs) : lhs.dateAdded > rhs.dateAdded }
        }
        let right = server.map(LibraryEntry.server)
        if sort == .lastPlayed || sort == .progress { return left + right }

        var result: [LibraryEntry] = []
        result.reserveCapacity(left.count + right.count)
        var i = 0, j = 0
        while i < left.count, j < right.count {
            if order(right[j], left[i]) {
                result.append(right[j]); j += 1
            } else {
                result.append(left[i]); i += 1
            }
        }
        return result + left[i...] + right[j...]
    }

    private static func byTitle(_ lhs: LibraryEntry, _ rhs: LibraryEntry) -> Bool {
        lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }
}

extension LibraryEntry {
    /// The Library's audiobook with this id; nil while iCloud has not brought it.
    @MainActor
    static func inLibrary(_ id: UUID) -> LibraryEntry? {
        AudiobookManager.shared.audiobooks.first { $0.id == id }.map(LibraryEntry.book)
    }

    /// The server's audiobook with this id, or the Library's once it has joined.
    @MainActor
    static func onServer(_ id: String) -> LibraryEntry? {
        AudiobookShelfService.shared.libraryBooks[id].map(LibraryEntry.book)
            ?? AudiobookShelfCatalog.shared.items.first { $0.id == id }.map(LibraryEntry.server)
    }

    /// The Library's audiobook; a server's joins first, which says why itself when it cannot.
    @MainActor
    func joined() async -> AudiobookModel? {
        switch self {
        case .book(let book): book
        case .server(let item): await AudiobookShelfService.shared.streamingBook(for: item)
        }
    }
}

extension LibraryEntry {
    /// The other audiobooks of any of `people`, in the Library and on the shown servers, by title. Another
    /// edition of this one is not another audiobook.
    @MainActor
    static func others(by people: [LibraryPerson], than audiobook: AudiobookModel) -> [LibraryEntry] {
        let linked = AudiobookShelfService.shared.libraryBooks
        let catalog = AudiobookShelfCatalog.shared
        let this = BookIdentity(audiobook)
        func isAnother(_ entry: LibraryEntry) -> Bool {
            people.contains { $0.matches(author: entry.author, narrator: entry.narrator) } && BookLikeness(entry.identity, this) != .same
        }
        // Narrowed first: what is visible is asked of the disk, one audiobook at a time.
        let books = AudiobookManager.shared.audiobooks.filter { $0.id != audiobook.id && isAnother(.book($0)) }
        let items = catalog.unjoined(linked: linked).map(LibraryEntry.server).filter(isAnother)
        return (catalog.visible(books, linked: linked).map(LibraryEntry.book) + items)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var identity: BookIdentity {
        switch self {
        case .book(let book): BookIdentity(book)
        case .server(let item): BookIdentity(item)
        }
    }
}
