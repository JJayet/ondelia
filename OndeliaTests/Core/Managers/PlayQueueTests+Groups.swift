import Foundation
import LibraryModels
import Testing
@testable import Isora

// MARK: - Collections added whole

extension PlayQueueTests {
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

        #expect(pop(queue, from: library)?.id == one.id)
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

    @Test("A Collection that becomes part of another waits as that one")
    func groupIsRegrouped() {
        let (one, two, three) = (book("1"), book("2"), book("3"))
        let world = UUID()
        queue.add([one, two], of: saga, named: "Saga", next: false)
        queue.regroup(saga, as: world, named: "World")
        #expect(shown([one, two]) == ["World: 1, 2"])
        #expect(!queue.holds(saga))
        // It waits already.
        queue.add([three], of: saga, named: "Saga", next: false)
        queue.regroup(saga, as: world, named: "World")
        #expect(shown([one, two, three]) == ["World: 1, 2, 3"])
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
            #expect(queue.bookIDs.first == book.id)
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
