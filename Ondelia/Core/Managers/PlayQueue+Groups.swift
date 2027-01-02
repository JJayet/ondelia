import Foundation
import LibraryModels

// MARK: - Collections added whole
extension PlayQueue {
    /// Books added together, as the Collection they are in.
    struct Group: Codable, Equatable, Identifiable {
        /// The Collection's.
        let id: UUID
        /// The Collection's too, as it was then: it can be deleted while its books wait.
        let name: String
        /// Those already played as well: one that another audiobook interrupts comes back to the
        /// head of the queue, and is with the others again.
        var bookIDs: [UUID]
    }

    /// A line of Up Next: an audiobook, or a Collection's, which move and leave as one.
    enum Row: Identifiable {
        case book(AudiobookModel)
        case group(Group, [AudiobookModel])

        var id: UUID {
            switch self {
            case .book(let book): book.id
            case .group(let group, _): group.id
            }
        }

        var books: [AudiobookModel] {
            switch self {
            case .book(let book): [book]
            case .group(_, let books): books
            }
        }
    }

    /// `books`, in queue order, as rows. A group is the first run of its books: one that ended up
    /// elsewhere, moved by a version that knows no groups, is a row of its own. So is the last
    /// one left.
    func rows(_ books: [AudiobookModel]) -> [Row] {
        var rows: [Row] = []
        var shown: Set<UUID> = []
        var rest = books[...]
        while let first = rest.first {
            guard let group = groups.first(where: { !shown.contains($0.id) && $0.bookIDs.contains(first.id) }) else {
                rows.append(.book(first))
                rest = rest.dropFirst()
                continue
            }
            shown.insert(group.id)
            let run = Array(rest.prefix { group.bookIDs.contains($0.id) })
            rows.append(run.count > 1 ? .group(group, run) : .book(first))
            rest = rest.dropFirst(run.count)
        }
        return rows
    }

    /// Whether books of the Collection `id`, added whole, are still to come after `current`, the one in the player.
    func holds(_ id: UUID, after current: AudiobookModel? = nil) -> Bool {
        groups.contains { $0.id == id && $0.bookIDs.contains { $0 != current?.id && bookIDs.contains($0) } }
    }

    /// Adds `books` as one, in the order given: right after the audiobook playing, or on the end.
    /// Those already waiting join the others.
    func add(_ books: [AudiobookModel], of id: UUID, named name: String, next: Bool) {
        let added = books.map(\.id)
        guard !added.isEmpty else { return }
        leaveGroups(added)
        // The groups played to their end go here: there is nothing left of them to show.
        groups.removeAll { $0.id == id || !$0.bookIDs.contains(where: bookIDs.contains) }
        groups.append(Group(id: id, name: name, bookIDs: added))
        let others = bookIDs.filter { !added.contains($0) }
        bookIDs = next ? added + others : others + added
        save()
    }

    /// Puts `book` with the group `id`, after those of its books in `earlier`. False when the
    /// group is gone, taken out or separated by the listener.
    func insert(_ book: AudiobookModel, in id: UUID, after earlier: Set<UUID>) -> Bool {
        guard groups.contains(where: { $0.id == id }) else { return false }
        leaveGroups([book.id])
        bookIDs.removeAll { $0 == book.id }
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return false }
        let members = groups[index].bookIDs
        // Before the first that comes after it; all of them being played already, it is next.
        let place = bookIDs.lastIndex { members.contains($0) && earlier.contains($0) }.map { $0 + 1 }
            ?? bookIDs.firstIndex(where: members.contains) ?? 0
        groups[index].bookIDs.append(book.id)
        bookIDs.insert(book.id, at: place)
        save()
        return true
    }

    /// The Collection `id` is now part of another, or that other one.
    func regroup(_ id: UUID, as collection: UUID, named name: String) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        let books = groups.remove(at: index).bookIDs
        if let other = groups.firstIndex(where: { $0.id == collection }) {
            groups[other].bookIDs += books.filter { !groups[other].bookIDs.contains($0) }
        } else {
            groups.append(Group(id: collection, name: name, bookIDs: books))
        }
        save()
    }

    /// Its books become rows like the others, where they are.
    func separate(_ group: Group) {
        groups.removeAll { $0.id == group.id }
        save()
    }

    /// What `remove(_: Row)` took out, for `putBack`.
    struct Removed {
        let row: Row
        let index: Int
    }

    func remove(_ row: Row) -> Removed? {
        let removed = Set(row.books.map(\.id))
        guard let index = bookIDs.firstIndex(where: removed.contains) else { return nil }
        bookIDs.removeAll(where: removed.contains)
        if case .group(let group, _) = row { groups.removeAll { $0.id == group.id } }
        save()
        return Removed(row: row, index: index)
    }

    /// Undoes a removal, around whatever changed since.
    func putBack(_ removed: Removed) {
        let books = removed.row.books.map(\.id).filter { !bookIDs.contains($0) }
        guard !books.isEmpty else { return }
        if case .group(let group, _) = removed.row {
            leaveGroups(books)
            groups.removeAll { $0.id == group.id }
            groups.append(group)
        }
        bookIDs.insert(contentsOf: books, at: min(removed.index, bookIDs.count))
        save()
    }

    /// Takes a Collection out, whether its books are still together or were separated.
    func remove(_ books: [AudiobookModel], of id: UUID) {
        let members = groups.first { $0.id == id }?.bookIDs ?? []
        let removed = Set(books.map(\.id) + members)
        groups.removeAll { $0.id == id }
        bookIDs.removeAll(where: removed.contains)
        save()
    }

    /// A book is in one group at most, the last it was added with; none once added by itself.
    func leaveGroups(_ ids: [UUID]) {
        for index in groups.indices where groups[index].bookIDs.contains(where: ids.contains) {
            groups[index].bookIDs.removeAll(where: ids.contains)
        }
    }
}
