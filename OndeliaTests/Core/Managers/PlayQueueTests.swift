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

    @Test("The audiobook in the player is not offered for Up Next, only taken out of it")
    func playingIsNotOffered() {
        let (playing, other) = (book("Playing"), book("Other"))
        #expect(!queue.offers(playing, whilePlaying: playing))
        #expect(queue.offers(other, whilePlaying: playing))
        #expect(queue.offers(playing, whilePlaying: nil))

        queue.append(playing)
        #expect(queue.offers(playing, whilePlaying: playing))
    }

    @Test("An audiobook left under way is next again, ahead of the rest")
    func interruptedIsNext() {
        let (left, waiting, started) = (book("Left"), book("Waiting"), book("Started"))
        left.currentPosition = 600
        for book in [waiting, started, left] { queue.append(book) }

        queue.interrupt(left, with: started)
        #expect(queue.bookIDs == [left.id, waiting.id])

        // And back: the other one waits in its place.
        started.currentPosition = 30
        queue.interrupt(started, with: left)
        #expect(queue.bookIDs == [started.id, waiting.id])
    }

    @Test("Only an audiobook under way is put back in Up Next", arguments: [(0.0, false), (3600.0, true)])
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

    // MARK: - Collections added whole

    private let saga = UUID()

    /// The rows as their titles: "Dune", or "Saga: 1, 2" for a group.
    private func shown(_ library: [AudiobookModel]) -> [String] {
        queue.rows(queue.books(in: library)).map { row in
            let titles = row.books.map { $0.title ?? "" }.joined(separator: ", ")
            if case .group(let group, _) = row { return "\(group.name): \(titles)" }
            return titles
        }
    }

    @Test("A collection goes on the end, or right after the audiobook playing, as one row")
    func groupIsAdded() {
        let dune = book("Dune")
        let volumes = [book("1"), book("2"), book("3")]
        queue.append(dune)

        queue.add(volumes, of: saga, named: "Saga", next: false)
        #expect(shown([dune] + volumes) == ["Dune", "Saga: 1, 2, 3"])
        #expect(queue.holds(saga))

        queue.add(volumes, of: saga, named: "Saga", next: true)
        #expect(shown([dune] + volumes) == ["Saga: 1, 2, 3", "Dune"])
        #expect(queue.groups.count == 1)
    }

    @Test("A volume already waiting joins the others")
    func groupTakesQueuedVolume() {
        let (dune, one, two) = (book("Dune"), book("1"), book("2"))
        for book in [two, dune] { queue.append(book) }
        queue.add([one, two], of: saga, named: "Saga", next: false)
        #expect(shown([dune, one, two]) == ["Dune", "Saga: 1, 2"])
    }

    @Test("The volume playing leaves its collection, and is with it again once interrupted")
    func groupTakesInterruptedVolumeBack() {
        let (dune, one, two, three) = (book("Dune"), book("1"), book("2"), book("3"))
        let library = [dune, one, two, three]
        queue.add([one, two, three], of: saga, named: "Saga", next: false)

        #expect(queue.popNext(from: library)?.id == one.id)
        #expect(shown(library) == ["Saga: 2, 3"])

        one.currentPosition = 600
        queue.interrupt(one, with: dune)
        #expect(shown(library) == ["Saga: 1, 2, 3"])
    }

    @Test("The last volume left is a row like the others")
    func lastVolumeIsPlainRow() {
        let volumes = [book("1"), book("2")]
        queue.add(volumes, of: saga, named: "Saga", next: false)
        queue.remove(volumes[0])
        #expect(shown(volumes) == ["2"])
        #expect(queue.holds(saga))
        queue.remove(volumes[1])
        #expect(!queue.holds(saga))
    }

    @Test("A collection moves as one")
    func groupMoves() {
        let (dune, emma) = (book("Dune"), book("Emma"))
        let volumes = [book("1"), book("2")]
        let library = [dune, emma] + volumes
        for book in [dune, emma] { queue.append(book) }
        queue.add(volumes, of: saga, named: "Saga", next: false)

        queue.move(queue.rows(queue.books(in: library)), fromOffsets: [2], toOffset: 1)
        #expect(shown(library) == ["Dune", "Saga: 1, 2", "Emma"])
    }

    @Test("A server's volumes find their place among the others as they come")
    func volumesAreInserted() {
        let (dune, one, two, three) = (book("Dune"), book("1"), book("2"), book("3"))
        let library = [dune, one, two, three]
        queue.add([two], of: saga, named: "Saga", next: true)
        queue.append(dune)

        #expect(queue.insert(one, in: saga, after: []))
        #expect(queue.insert(three, in: saga, after: [one.id, two.id]))
        #expect(shown(library) == ["Saga: 1, 2, 3", "Dune"])
        #expect(!queue.insert(three, in: UUID(), after: []))
    }

    @Test("Separated, its books stay where they are, each on its row")
    func groupIsSeparated() throws {
        let dune = book("Dune")
        let volumes = [book("1"), book("2")]
        queue.add(volumes, of: saga, named: "Saga", next: false)
        queue.append(dune)
        queue.separate(try #require(queue.groups.first))
        #expect(shown([dune] + volumes) == ["1", "2", "Dune"])
        #expect(!queue.holds(saga))
    }

    @Test("Taken out, it leaves with all its books, and Undo puts them back in place")
    func groupIsRemovedAndPutBack() throws {
        let (dune, emma) = (book("Dune"), book("Emma"))
        let volumes = [book("1"), book("2")]
        let library = [dune, emma] + volumes
        queue.append(dune)
        queue.add(volumes, of: saga, named: "Saga", next: false)
        queue.append(emma)

        let removed = try #require(queue.remove(queue.rows(queue.books(in: library))[1]))
        #expect(shown(library) == ["Dune", "Emma"])
        #expect(!queue.holds(saga))

        queue.putBack(removed)
        #expect(shown(library) == ["Dune", "Saga: 1, 2", "Emma"])
    }

    @Test("Put first, then taken back, a book waits where it did: nowhere, further down, or with its group")
    func prependIsUndone() {
        let (dune, emma, circe) = (book("Dune"), book("Emma"), book("Circe"))
        let volumes = [book("1"), book("2"), book("3")]
        let library = [dune, emma, circe] + volumes
        queue.append(dune)
        queue.append(emma)
        queue.add(volumes, of: saga, named: "Saga", next: false)
        let before = shown(library)

        for book in [circe, emma, volumes[1]] {
            let place = queue.place(of: book)
            queue.prepend(book)
            #expect(queue.next == book.id)
            queue.putBack(book, at: place)
            #expect(shown(library) == before)
        }

        // Around what changed since; and one that was played is not brought back.
        let place = queue.place(of: emma)
        queue.prepend(emma)
        queue.append(circe)
        queue.putBack(emma, at: place)
        #expect(shown(library) == before + ["Circe"])
        queue.prepend(emma)
        queue.remove(emma)
        queue.putBack(emma, at: place)
        #expect(!queue.contains(emma))
    }

    @Test("Volumes that ended up apart are not shown as together")
    func scatteredGroup() throws {
        let dune = book("Dune")
        let volumes = [book("1"), book("2"), book("3")]
        queue.add(volumes, of: saga, named: "Saga", next: false)
        // A version of the app that knows no groups put another audiobook in the middle.
        try #require(UserDefaults(suiteName: suiteName))
            .set([volumes[0], volumes[1], dune, volumes[2]].map(\.id.uuidString), forKey: PlayQueue.defaultsKey)
        queue.reload()
        #expect(shown([dune] + volumes) == ["Saga: 1, 2", "Dune", "3"])
    }

    @Test("Groups survive a new instance, and a change made on another device")
    func groupsPersist() throws {
        let volumes = [book("1"), book("2")]
        queue.add(volumes, of: saga, named: "Saga", next: false)
        let other = PlayQueue(defaults: try #require(UserDefaults(suiteName: suiteName)))
        #expect(other.groups == queue.groups)

        other.separate(try #require(other.groups.first))
        queue.reload()
        #expect(shown(volumes) == ["1", "2"])
    }

    @Test("A merged audiobook takes the place its first source had in the collection")
    func mergedVolumeStaysInGroup() {
        let (one, two, three, merged) = (book("1"), book("2"), book("3"), book("1 and 2"))
        queue.add([one, two, three], of: saga, named: "Saga", next: false)
        queue.replace([one.id, two.id], with: merged.id)
        #expect(shown([merged, three]) == ["Saga: 1 and 2, 3"])
    }
}
