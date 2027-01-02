import LibraryModels
import Testing
import Foundation
@testable import Isora

@MainActor
struct PlayQueueTests {
    let suiteName = "PlayQueueTests.\(UUID().uuidString)"
    let defaults: UserDefaults
    let queue: PlayQueue
    let saga = UUID()

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        queue = PlayQueue(defaults: defaults)
    }

    func book(_ title: String) -> AudiobookModel {
        AudiobookModel(title: title, duration: 3600)
    }

    /// The end of an audiobook: the first that can play leaves the queue for the player.
    func pop(
        _ queue: PlayQueue, from library: [AudiobookModel], where isPlayable: (AudiobookModel) -> Bool = { _ in true }
    ) -> AudiobookModel? {
        let next = queue.firstPlayable(in: library, where: isPlayable)
        if let next { queue.start(next) }
        return next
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

    @Test("The audiobook in the player is not offered for Up Next, even when it waits there")
    func playingIsNotOffered() {
        let (playing, other) = (book("Playing"), book("Other"))
        #expect(!queue.offers(playing, whilePlaying: playing))
        #expect(queue.offers(other, whilePlaying: playing))
        #expect(queue.offers(playing, whilePlaying: nil))

        queue.append(playing)
        #expect(!queue.offers(playing, whilePlaying: playing))
    }

    @Test("The audiobook in the player never comes after itself, though the queue can hold it")
    func playingIsNotNext() {
        let (playing, next, last) = (book("Playing"), book("Next"), book("Last"))
        let library = [last, next, playing]
        for book in [playing, next, last] { queue.append(book) }

        #expect(queue.books(in: library, after: playing).map(\.id) == [next.id, last.id])
        #expect(queue.firstPlayable(in: library, after: playing)?.id == next.id)
        #expect(queue.isNext(next, after: playing))
        #expect(!queue.isNext(playing, after: playing))

        // Nothing in the player: it is the first again.
        #expect(queue.books(in: library, after: nil).map(\.id) == queue.bookIDs)
        #expect(queue.isNext(playing, after: nil))
    }

    @Test("An audiobook left under way is next again, ahead of the rest")
    func interruptedIsNext() {
        let (left, waiting, started) = (book("Left"), book("Waiting"), book("Started"))
        left.currentPosition = 600
        for book in [waiting, started, left] { queue.append(book) }

        queue.interrupt(left, with: started)
        #expect(queue.bookIDs == [left.id, waiting.id])

        // And back: the other one waits in its place, hardly begun as it is, since it was queued.
        started.currentPosition = 30
        queue.interrupt(started, with: left)
        #expect(queue.bookIDs == [started.id, waiting.id])
    }

    @Test("Only an audiobook under way is put back in Up Next", arguments: [(0.0, false), (299.0, false), (3600.0, true)])
    func interruptedNotUnderWay(position: TimeInterval, isFinished: Bool) {
        let (left, waiting, started) = (book("Left"), book("Waiting"), book("Started"))
        left.currentPosition = position
        left.isFinished = isFinished
        queue.append(waiting)

        queue.interrupt(left, with: started)
        #expect(queue.bookIDs == [waiting.id])
    }

    @Test("An audiobook opened again does not interrupt itself")
    func reopenedIsNotInterrupted() {
        let playing = book("Playing")
        playing.currentPosition = 600
        queue.interrupt(playing, with: playing)
        #expect(queue.bookIDs.isEmpty)
    }

    @Test("Finishing an audiobook takes it out of Up Next")
    func finishedLeavesUpNext() {
        let left = book("Left")
        PlayQueue.shared.append(left)
        defer { PlayQueue.shared.remove(left) }
        func report(_ change: ListenerState.Change, finishedChanged: Bool) {
            ListenerState.Outbound.upNext.notify(
                .init(change: change, audiobook: left, source: .player, finishedChanged: finishedChanged)
            )
        }

        report(.position(600), finishedChanged: false)
        #expect(PlayQueue.shared.contains(left))

        left.isFinished = true
        report(.finish, finishedChanged: true)
        #expect(!PlayQueue.shared.contains(left))
    }

    @Test("move reorders the queue")
    func moveReorders() {
        let books = [book("A"), book("B"), book("C")]
        for book in books { queue.append(book) }
        queue.move(books.map(PlayQueue.Row.book), fromOffsets: [2], toOffset: 0)
        #expect(queue.bookIDs == [books[2].id, books[0].id, books[1].id])
    }

    @Test("Moving a row of a list that leaves some books out moves that book")
    func moveInFilteredList() {
        let hidden = book("Hidden")
        let books = [book("A"), book("B"), book("C")]
        for book in [hidden] + books { queue.append(book) }
        // The first row shown is the second in the queue.
        queue.move(books.map(PlayQueue.Row.book), fromOffsets: [0], toOffset: 2)
        #expect(queue.bookIDs == [hidden.id, books[1].id, books[0].id, books[2].id])
    }

    @Test("What plays next passes over a book that cannot play and keeps it queued")
    func playsNextSkipsUnplayable() {
        let missing = book("Missing")
        let next = book("Next")
        queue.append(missing)
        queue.append(next)

        #expect(pop(queue, from: [missing, next]) { $0.id != missing.id }?.id == next.id)
        #expect(queue.bookIDs == [missing.id])
        #expect(pop(queue, from: [missing, next]) { $0.id != missing.id } == nil)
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

    @Test("What plays next passes over an audiobook the library does not hold yet and keeps it queued")
    func playsNextSkipsUnknown() {
        let onItsWay = book("On its way")
        let next = book("Next")
        queue.append(onItsWay)
        queue.append(next)

        #expect(pop(queue, from: [next])?.id == next.id)
        #expect(queue.bookIDs == [onItsWay.id])
        #expect(pop(queue, from: [next]) == nil)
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
