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
    /// The last audiobook that left the queue for the player.
    private static let startedKey = "playQueue.startedID"
    /// Heard for less than this, an audiobook was only looked into.
    static let enoughHeard: TimeInterval = 300

    /// Ordered book ids, first = next to play.
    var bookIDs: [UUID]

    /// The Collections added whole. Which of their books still wait, and where, is for `bookIDs`
    /// alone to say.
    var groups: [Group]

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
    /// still to come.
    func offers(_ book: AudiobookModel, whilePlaying current: AudiobookModel?) -> Bool {
        book.id != current?.id
    }

    func append(_ book: AudiobookModel) {
        guard !contains(book) else { return }
        leaveGroups([book.id])
        bookIDs.append(book.id)
        save()
    }

    /// Whether `book` is what comes after `current`, the one in the player.
    func isNext(_ book: AudiobookModel, after current: AudiobookModel?) -> Bool {
        bookIDs.first { $0 != current?.id } == book.id
    }

    /// Right after the audiobook playing, ahead of the rest.
    func prepend(_ book: AudiobookModel) {
        leaveGroups([book.id])
        bookIDs = [book.id] + bookIDs.filter { $0 != book.id }
        save()
    }

    /// Where a book waits, for `putBack` once `prepend` moved it; nowhere, for one that does not.
    struct Place {
        let index: Int?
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

    /// Undoes a removal that left its group alone, as `remove` does. One added again since stays where it is.
    func putBack(_ book: AudiobookModel, removedFrom place: Place) {
        guard let index = place.index, !contains(book) else { return }
        bookIDs.insert(book.id, at: min(index, bookIDs.count))
        save()
    }

    /// `book` takes the player from `interrupted`. Left under way, that one is next again, ahead
    /// of the rest; and the one now playing is no longer still to come. Hardly begun, it goes back to its
    /// place in the Library, unless it was the queue that brought it.
    func interrupt(_ interrupted: AudiobookModel, with book: AudiobookModel) {
        guard interrupted.id != book.id else { return }
        let isWaiting = interrupted.currentPosition >= Self.enoughHeard
            || (interrupted.currentPosition > 0 && defaults.string(forKey: Self.startedKey) == interrupted.id.uuidString)
        var order = bookIDs.filter { $0 != book.id }
        if isWaiting, !interrupted.isFinished {
            order = [interrupted.id] + order.filter { $0 != interrupted.id }
        }
        if bookIDs.contains(book.id) { defaults.set(book.id.uuidString, forKey: Self.startedKey) }
        guard order != bookIDs else { return }
        bookIDs = order
        save()
    }

    /// `book` goes to the player with none before it, or plays there after it opened by itself.
    func start(_ book: AudiobookModel) {
        if contains(book) { defaults.set(book.id.uuidString, forKey: Self.startedKey) }
        remove(book)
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

    /// What comes after `current`, the audiobook in the player: never that one. The queue can hold it all the same,
    /// until it plays: it opened by itself at launch, or another device has it waiting.
    func books(in library: [AudiobookModel], after current: AudiobookModel?) -> [AudiobookModel] {
        books(in: library).filter { $0.id != current?.id }
    }

    /// The first queued book in `library` that can play after `current`, nil if there is none. One whose audio is
    /// missing keeps its place, for when it is back, and so does one the library does not hold yet.
    func firstPlayable(
        in library: [AudiobookModel], after current: AudiobookModel? = nil,
        where isPlayable: (AudiobookModel) -> Bool = { _ in true }
    ) -> AudiobookModel? {
        books(in: library, after: current).first(where: isPlayable)
    }

    func save() {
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

extension PlayQueue {
    /// What putting an audiobook next is called: after the one under way, or with none, simply Up Next.
    static var addTitle: String {
        guard let current = GlobalAudioManager.shared.bookUnderway else {
            return NSLocalizedString("Add to “Up Next”", comment: "Put an audiobook first in Up Next, with none playing")
        }
        return String(
            format: NSLocalizedString("Listen after %@", comment: "Book page: put it first in Up Next, after the audiobook playing"),
            current.title ?? AudiobookModel.unknownTitle
        )
    }
}
