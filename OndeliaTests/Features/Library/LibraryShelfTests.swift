import Foundation
import LibraryModels
import Testing
@testable import Isora

@MainActor
struct LibraryShelfTests {
    private let manager = AudiobookManager(swiftDataController: .inMemory())

    private func key(_ filter: LibraryView.FilterOption = .all) -> LibraryShelf.Key {
        LibraryShelf.Key(filter: filter, sort: .title, library: manager.libraryVersion)
    }

    private func addBooks() -> (AudiobookModel, AudiobookModel) {
        let dune = AudiobookModel(title: "Dune", author: "Frank Herbert", duration: 100)
        let emma = AudiobookModel(title: "Emma", author: "Jane Austen", duration: 100, currentPosition: 10)
        manager.swiftDataController.context.insert(dune)
        manager.swiftDataController.context.insert(emma)
        manager.refreshAudiobooks()
        return (dune, emma)
    }

    @Test("A position that moves on works the shelf out again, and the screen is left alone")
    func positionMoves() async throws {
        let (_, emma) = addBooks()
        let shelf = LibraryShelf(of: manager)
        #expect(shelf.content(for: key(.inProgress)).books.map(\.title) == ["Emma"])

        emma.currentPosition = 20
        try await Task.sleep(for: .milliseconds(100))
        #expect(shelf.revision == 0)
    }

    @Test("An audiobook that starts joins what is in progress, without a new key")
    func bookStarts() async throws {
        let (dune, _) = addBooks()
        let shelf = LibraryShelf(of: manager)
        let key = key(.inProgress)
        _ = shelf.content(for: key)

        dune.currentPosition = 5
        #expect(await waitUntil { shelf.revision > 0 })
        #expect(shelf.content(for: key).books.map(\.title) == ["Dune", "Emma"])
    }

    @Test("Over the shelf: what was played last, or what the player has just started")
    func hero() {
        let (dune, emma) = addBooks()
        let ulysses = AudiobookModel(title: "Ulysses", duration: 200, currentPosition: 50, lastPlayed: .now)
        emma.lastPlayed = .now.addingTimeInterval(-60)
        let books = [dune, emma, ulysses]
        #expect(LibraryShelf.hero(among: books, loaded: nil) === ulysses)
        #expect(LibraryShelf.hero(among: books, loaded: emma) === ulysses)
        #expect(LibraryShelf.hero(among: books, loaded: dune) === dune)

        ulysses.isFinished = true
        #expect(LibraryShelf.hero(among: books, loaded: ulysses) === emma)
        #expect(LibraryShelf.hero(among: [dune, ulysses], loaded: ulysses) === ulysses)
    }

    @Test("A deleted audiobook is gone as soon as the library is read again")
    func bookDeleted() {
        let (dune, _) = addBooks()
        let shelf = LibraryShelf(of: manager)
        #expect(shelf.content(for: key()).books.count == 2)

        manager.deleteAudiobook(dune)
        #expect(shelf.content(for: key()).books.map(\.title) == ["Emma"])
    }

    @Test("A filter picks the collections, and each one still counts all of its audiobooks")
    func filteredCollectionsStayWhole() {
        let (dune, emma) = addBooks()
        let ulysses = AudiobookModel(title: "Ulysses", author: "James Joyce", duration: 200)
        ulysses.isFinished = true
        manager.swiftDataController.context.insert(ulysses)
        manager.refreshAudiobooks()
        _ = manager.createCollection(name: "Classics", books: [ulysses, dune])
        _ = manager.createCollection(name: "Started", books: [emma])
        let shelf = LibraryShelf(of: manager)

        let content = shelf.content(for: key(.notStarted))
        #expect(content.books.map(\.title) == ["Dune"])
        #expect(content.groups.map(\.name) == ["Classics"])
        #expect(content.recentGroups.map(\.name) == ["Classics"])
        #expect(content.groups.first?.books.map(\.title) == ["Ulysses", "Dune"])
        #expect(content.groups.first?.totalDuration == 300)
        #expect(content.groups.first?.progressFraction == 200.0 / 300)
    }

    @Test("Narrowed to a person, the shelf lists only their audiobooks and nobody's empty collections")
    func onePerson() {
        _ = addBooks()
        _ = manager.createCollection(name: "Empty", books: [])
        let shelf = LibraryShelf(of: manager)
        var key = key()
        #expect(shelf.content(for: key).groups.count == 1)

        key.person = LibraryPerson(role: .author, name: "jane austen")
        #expect(shelf.content(for: key).books.map(\.title) == ["Emma"])
        #expect(shelf.content(for: key).groups.isEmpty)

        key.person = LibraryPerson(role: .narrator, name: "Jane Austen")
        #expect(shelf.content(for: key).books.isEmpty)
    }
}
