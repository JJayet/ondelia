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
@MainActor
@Observable
final class PlayQueue {
    static let shared = PlayQueue()

    static let defaultsKey = "playQueue.bookIDs"

    /// Ordered book ids, first = next to play.
    private(set) var bookIDs: [UUID]

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        bookIDs = Self.stored(in: defaults)
    }

    private static func stored(in defaults: UserDefaults) -> [UUID] {
        (defaults.stringArray(forKey: defaultsKey) ?? []).compactMap(UUID.init(uuidString:))
    }

    /// Another device changed the queue.
    func reload() {
        let stored = Self.stored(in: defaults)
        if stored != bookIDs { bookIDs = stored }
    }

    func contains(_ book: AudiobookModel) -> Bool { bookIDs.contains(book.id) }

    /// Whether a menu can offer to add or remove `book`. The one in the player, `current`, is not
    /// still to come: it can only be taken out.
    func offers(_ book: AudiobookModel, whilePlaying current: AudiobookModel?) -> Bool {
        contains(book) || book.id != current?.id
    }

    func append(_ book: AudiobookModel) {
        guard !contains(book) else { return }
        bookIDs.append(book.id)
        save()
    }

    var next: UUID? { bookIDs.first }

    /// Right after the audiobook playing, ahead of the rest.
    func prepend(_ book: AudiobookModel) {
        bookIDs = [book.id] + bookIDs.filter { $0 != book.id }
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

    /// Moves rows of a list showing `shown`, which can leave out part of the queue: a book the
    /// Library no longer holds, or the one a collection plays next. Those keep their place.
    func move(_ shown: [AudiobookModel], fromOffsets: IndexSet, toOffset: Int) {
        var order = shown.map(\.id).filter(bookIDs.contains)
        guard order.count == shown.count else { return }
        let moved = Set(order)
        order.move(fromOffsets: fromOffsets, toOffset: toOffset)
        var next = order.makeIterator()
        bookIDs = bookIDs.map { moved.contains($0) ? next.next() ?? $0 : $0 }
        save()
    }

    /// A Merge puts the merged audiobook where the first of its queued sources was.
    func replace(_ sourceIDs: Set<UUID>, with mergedID: UUID) {
        let replaced = bookIDs.replacingSources(sourceIDs, with: mergedID)
        guard replaced != bookIDs else { return }
        bookIDs = replaced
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
        if defaults === UserDefaults.standard { SettingsSync.publish(Self.defaultsKey) }
    }
}
