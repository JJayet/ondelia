import Foundation
import LibraryModels
import SwiftUI

/// Books stacked to be read next. When the playing book ends, `GlobalAudioManager` pops the
/// head of this queue and plays it. The listener stacks them, and so does starting another book:
/// the one it interrupts waits at the head.
///
/// Only the ids are kept, in `UserDefaults` — the books themselves already live in SwiftData,
/// so there is nothing here worth a schema of its own. `SettingsSync` carries them between
/// devices, whole: the last change made anywhere wins.
///
/// What was added together is kept beside the ids, under a key of its own (`groups`): a version
/// of the app that knows nothing of it still reads the same books in the same order.
@MainActor
@Observable
final class PlayQueue {
    static let shared = PlayQueue()

    static let defaultsKey = "playQueue.bookIDs"
    static let groupsKey = "playQueue.groups"

    /// Ordered book ids, first = next to play.
    private(set) var bookIDs: [UUID]

    /// The Collections added whole. Which of their books still wait, and where, is for `bookIDs`
    /// alone to say.
    private(set) var groups: [Group]

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        bookIDs = Self.stored(in: defaults)
        groups = Self.storedGroups(in: defaults)
    }

    private static func stored(in defaults: UserDefaults) -> [UUID] {
        (defaults.stringArray(forKey: defaultsKey) ?? []).compactMap(UUID.init(uuidString:))
    }

    private static func storedGroups(in defaults: UserDefaults) -> [Group] {
        guard let data = defaults.data(forKey: groupsKey) else { return [] }
        return (try? JSONDecoder().decode([Group].self, from: data)) ?? []
    }

    /// Another device changed the queue.
    func reload() {
        let stored = Self.stored(in: defaults)
        if stored != bookIDs { bookIDs = stored }
        let storedGroups = Self.storedGroups(in: defaults)
        if storedGroups != groups { groups = storedGroups }
    }

    func contains(_ book: AudiobookModel) -> Bool { bookIDs.contains(book.id) }

    /// Whether a menu can offer to add or remove `book`. The one in the player, `current`, is not
    /// still to come: it can only be taken out.
    func offers(_ book: AudiobookModel, whilePlaying current: AudiobookModel?) -> Bool {
        contains(book) || book.id != current?.id
    }

    func append(_ book: AudiobookModel) {
        guard !contains(book) else { return }
        leaveGroups([book.id])
        bookIDs.append(book.id)
        save()
    }

    var next: UUID? { bookIDs.first }

    /// Right after the audiobook playing, ahead of the rest.
    func prepend(_ book: AudiobookModel) {
        leaveGroups([book.id])
        bookIDs = [book.id] + bookIDs.filter { $0 != book.id }
        save()
    }

    /// Where a book waits, for `putBack` once `prepend` moved it; nowhere, for one that does not.
    struct Place {
        fileprivate let index: Int?
        fileprivate let group: UUID?
    }

    func place(of book: AudiobookModel) -> Place {
        Place(index: bookIDs.firstIndex(of: book.id), group: groups.first { $0.bookIDs.contains(book.id) }?.id)
    }

    /// Undoes a `prepend`, around whatever changed since: the book waits where it did, or no more. One that was
    /// played meanwhile stays out.
    func putBack(_ book: AudiobookModel, at place: Place) {
        guard let current = bookIDs.firstIndex(of: book.id) else { return }
        bookIDs.remove(at: current)
        if let index = place.index {
            bookIDs.insert(book.id, at: min(index, bookIDs.count))
            if let group = groups.firstIndex(where: { $0.id == place.group }) {
                leaveGroups([book.id])
                groups[group].bookIDs.append(book.id)
            }
        }
        save()
    }

    /// `book` takes the player from `interrupted`. Left under way, that one is next again, ahead
    /// of the rest; and the one now playing is no longer still to come.
    func interrupt(_ interrupted: AudiobookModel, with book: AudiobookModel) {
        guard interrupted.id != book.id else { return }
        var order = bookIDs.filter { $0 != book.id }
        if interrupted.currentPosition > 0, !interrupted.isFinished {
            order = [interrupted.id] + order.filter { $0 != interrupted.id }
        }
        guard order != bookIDs else { return }
        bookIDs = order
        save()
    }

    func remove(_ book: AudiobookModel) {
        guard let index = bookIDs.firstIndex(of: book.id) else { return }
        bookIDs.remove(at: index)
        save()
    }

    func toggle(_ book: AudiobookModel) {
        contains(book) ? remove(book) : append(book)
    }

    /// Moves rows of a list showing `rows`, which can leave out part of the queue: a book the
    /// Library no longer holds, or the one a collection plays next. Those keep their place.
    func move(_ rows: [Row], fromOffsets: IndexSet, toOffset: Int) {
        var rows = rows
        rows.move(fromOffsets: fromOffsets, toOffset: toOffset)
        let order = rows.flatMap { $0.books.map(\.id) }
        guard order.allSatisfy(bookIDs.contains) else { return }
        let moved = Set(order)
        var next = order.makeIterator()
        bookIDs = bookIDs.map { moved.contains($0) ? next.next() ?? $0 : $0 }
        save()
    }

    /// A Merge puts the merged audiobook where the first of its queued sources was.
    func replace(_ sourceIDs: Set<UUID>, with mergedID: UUID) {
        let replaced = bookIDs.replacingSources(sourceIDs, with: mergedID)
        guard replaced != bookIDs else { return }
        bookIDs = replaced
        // One place, so one group: that of the first source, which the merged audiobook takes.
        if let first = groups.firstIndex(where: { $0.bookIDs.contains(where: sourceIDs.contains) }) {
            groups[first].bookIDs = groups[first].bookIDs.replacingSources(sourceIDs, with: mergedID)
        }
        save()
    }

    /// Books in queue order, resolved against a library. Ids with no book are skipped, not
    /// removed: the audiobook can still be on its way from the device that queued it.
    func books(in library: [AudiobookModel]) -> [AudiobookModel] {
        let byID = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return bookIDs.compactMap { byID[$0] }
    }

    /// Removes and returns the first queued book in `library` that can play, nil if there is
    /// none. One whose audio is missing keeps its place, for when it is back, and so does one
    /// the library does not hold yet.
    func popNext(
        from library: [AudiobookModel],
        where isPlayable: (AudiobookModel) -> Bool = { _ in true }
    ) -> AudiobookModel? {
        guard let next = books(in: library).first(where: isPlayable) else { return nil }
        remove(next)
        return next
    }

    private func save() {
        defaults.set(bookIDs.map(\.uuidString), forKey: Self.defaultsKey)
        // The same groups always make the same bytes, so an unchanged value is not sent again.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let none = Data("[]".utf8)
        let stored = (try? encoder.encode(groups)) ?? none
        let groupsChanged = stored != defaults.data(forKey: Self.groupsKey) ?? none
        if groupsChanged { defaults.set(stored, forKey: Self.groupsKey) }
        guard defaults === UserDefaults.standard else { return }
        SettingsSync.publish(Self.defaultsKey)
        if groupsChanged { SettingsSync.publish(Self.groupsKey) }
    }
}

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

    /// Whether books of the Collection `id`, added whole, are still waiting.
    func holds(_ id: UUID) -> Bool {
        groups.contains { $0.id == id && $0.bookIDs.contains(where: bookIDs.contains) }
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

    /// Its books become rows like the others, where they are.
    func separate(_ group: Group) {
        groups.removeAll { $0.id == group.id }
        save()
    }

    /// What `remove(_: Row)` took out, for `putBack`.
    struct Removed {
        let row: Row
        fileprivate let index: Int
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
    private func leaveGroups(_ ids: [UUID]) {
        for index in groups.indices where groups[index].bookIDs.contains(where: ids.contains) {
            groups[index].bookIDs.removeAll(where: ids.contains)
        }
    }
}
