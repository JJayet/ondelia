import LibraryModels
import Testing
import Foundation
@testable import Isora

@MainActor
struct PlayQueueTests {
    let suiteName = "PlayQueueTests.\(UUID().uuidString)"
    let defaults: UserDefaults
    let queue: PlayQueue

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        queue = PlayQueue(defaults: defaults)
    }

    private func book(_ title: String) -> AudiobookModel {
        AudiobookModel(title: title, duration: 3600)
    }

    @Test("append ignores a book already queued")
    func appendNoDuplicates() {
        let dune = book("Dune")
        let neuromancer = book("Neuromancer")
        queue.append(dune)
        queue.append(dune)
        queue.append(neuromancer)
        #expect(queue.bookIDs == [dune.id, neuromancer.id])
    }

    @Test("toggle appends then removes")
    func toggleAddsAndRemoves() {
        let dune = book("Dune")
        queue.toggle(dune)
        #expect(queue.contains(dune))
        queue.toggle(dune)
        #expect(queue.contains(dune) == false)
        #expect(queue.bookIDs.isEmpty)
    }

    @Test("move reorders the queue")
    func moveReorders() {
        let books = [book("A"), book("B"), book("C")]
        for book in books { queue.append(book) }
        queue.move(books, fromOffsets: [2], toOffset: 0)
        #expect(queue.bookIDs == [books[2].id, books[0].id, books[1].id])
    }

    @Test("Moving a row of a list that leaves some books out moves that book")
    func moveInFilteredList() {
        let hidden = book("Hidden")
        let books = [book("A"), book("B"), book("C")]
        for book in [hidden] + books { queue.append(book) }
        // The first row shown is the second in the queue.
        queue.move(books, fromOffsets: [0], toOffset: 2)
        #expect(queue.bookIDs == [hidden.id, books[1].id, books[0].id, books[2].id])
    }

    @Test("popNext passes over a book that cannot play and keeps it queued")
    func popNextSkipsUnplayable() {
        let missing = book("Missing")
        let next = book("Next")
        queue.append(missing)
        queue.append(next)

        #expect(queue.popNext(from: [missing, next]) { $0.id != missing.id }?.id == next.id)
        #expect(queue.bookIDs == [missing.id])
        #expect(queue.popNext(from: [missing, next]) { $0.id != missing.id } == nil)
        #expect(queue.bookIDs == [missing.id])
    }

    @Test("books(in:) skips ids missing from the library without touching the queue")
    func booksSkipsStaleIDs() {
        let kept = book("Kept")
        let gone = book("Gone")
        queue.append(gone)
        queue.append(kept)
        #expect(queue.books(in: [kept]).map(\.id) == [kept.id])
        #expect(queue.bookIDs == [gone.id, kept.id])
    }

    @Test("popNext passes over an audiobook the library does not hold yet and keeps it queued")
    func popNextSkipsUnknown() {
        let onItsWay = book("On its way")
        let next = book("Next")
        queue.append(onItsWay)
        queue.append(next)

        #expect(queue.popNext(from: [next])?.id == next.id)
        #expect(queue.bookIDs == [onItsWay.id])
        #expect(queue.popNext(from: [next]) == nil)
    }

    @Test("the queue survives a new instance on the same defaults")
    func persistenceRoundTrip() throws {
        let first = book("First")
        let second = book("Second")
        queue.append(first)
        queue.append(second)

        let reloaded = PlayQueue(defaults: try #require(UserDefaults(suiteName: suiteName)))
        #expect(reloaded.bookIDs == [first.id, second.id])
    }

    @Test("A change another device made replaces the queue")
    func reload() throws {
        let first = book("First")
        let second = book("Second")
        queue.append(first)
        try #require(UserDefaults(suiteName: suiteName))
            .set([second.id.uuidString, first.id.uuidString], forKey: PlayQueue.defaultsKey)

        queue.reload()
        #expect(queue.bookIDs == [second.id, first.id])
    }
}
