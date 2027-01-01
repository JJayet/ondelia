@testable import Isora
import LibraryModels
import Testing

@MainActor
@Suite("Collections: what a tile says")
struct CollectionCardTests {
    private func group(heard: Double) -> CollectionGroup {
        let books = [
            AudiobookModel(title: "One", duration: 100, currentPosition: heard),
            AudiobookModel(title: "Two", duration: 100)
        ]
        return CollectionGroup(collection: CollectionModel(name: "Evenings", bookIDs: books.map(\.id)), books: books)
    }

    @Test("Not started, its line is all there is to say")
    func notStarted() {
        let group = group(heard: 0)
        #expect(group.spoken(group.card) == group.card.summary)
    }

    @Test("Started, how far it was heard follows its line")
    func started() {
        let group = group(heard: 50)
        let spoken = group.spoken(group.card)
        #expect(spoken.hasPrefix(group.card.summary + ", "))
        #expect(spoken.contains("25"))
    }
}
