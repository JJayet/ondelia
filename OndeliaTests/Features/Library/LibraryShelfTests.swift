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
        #expect(shelf.content(for: key).continueReading.count == 2)
    }

    @Test("A deleted audiobook is gone as soon as the library is read again")
    func bookDeleted() {
        let (dune, _) = addBooks()
        let shelf = LibraryShelf(of: manager)
        #expect(shelf.content(for: key()).books.count == 2)

        manager.deleteAudiobook(dune)
        #expect(shelf.content(for: key()).books.map(\.title) == ["Emma"])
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
