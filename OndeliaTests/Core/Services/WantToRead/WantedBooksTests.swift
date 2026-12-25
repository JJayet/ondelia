import AudiobookShelfClient
import Foundation
@testable import Isora
import LibraryModels
import SwiftData
import Testing

@Suite("Want to Read")
@MainActor
struct WantedBooksTests {
    private let controller = SwiftDataController.inMemory()
    private let wanted: WantedBooks
    private let yesterday = Date(timeIntervalSinceNow: -24 * 3600)

    init() { wanted = WantedBooks(store: controller) }

    private func murderbot(source: WantedBook.Source = .librarian) -> WantedBook {
        WantedBook(
            title: "All Systems Red", author: "Martha Wells", duration: 11_700, reason: "A dry killer robot.",
            source: source, addedAt: yesterday
        )
    }

    private func audiobook(_ title: String, by author: String?, duration: TimeInterval = 0, added: Date = Date()) -> AudiobookModel {
        let book = AudiobookModel(title: title, author: author, duration: duration, dateAdded: added)
        controller.context.insert(book)
        return book
    }

    @Test("A book is added once, however it is written")
    func addsOnce() {
        let first = wanted.add(murderbot())
        let again = wanted.add(WantedBook(title: "All systems red (Unabridged)", author: "Wells", source: .tidbits))
        #expect(again.id == first.id)
        #expect(wanted.books.map(\.title) == ["All Systems Red"])
        wanted.remove(first.id)
        #expect(wanted.books.isEmpty)
    }

    @Test("Two devices' records of one book become the oldest, which keeps what the other knew")
    func foldsTwins() throws {
        let old = WantedBookModel(murderbot())
        var twin = murderbot(source: .hardcover)
        twin.id = UUID()
        twin.addedAt = Date()
        twin.hardcoverID = 7
        controller.context.insert(old)
        controller.context.insert(WantedBookModel(twin))
        wanted.reload()
        #expect(wanted.books.map(\.id) == [old.id])
        #expect(wanted.books.first?.hardcoverID == 7)
        #expect(try controller.context.fetchCount(FetchDescriptor<WantedBookModel>()) == 1)
    }

    @Test("The book itself is news as soon as it comes, and leaves the list once seen")
    func arrives() throws {
        wanted.add(murderbot())
        let book = audiobook("All Systems Red", by: "Martha Wells")
        wanted.look(in: [book], on: [])
        #expect(wanted.books.isEmpty)
        let arrival = try #require(wanted.arrivals.first)
        #expect(arrival.isSure)
        #expect(arrival.place == .library(book.id))

        wanted.dismiss(arrival, as: book)
        #expect(wanted.arrivals.isEmpty)
        wanted.restore(arrival)
        #expect(wanted.arrivals == [arrival])
    }

    @Test("A book that was there before it was wanted is no news")
    func wasThere() throws {
        wanted.add(murderbot())
        let before = yesterday.addingTimeInterval(-3600)
        wanted.look(in: [audiobook("All Systems Red", by: "Martha Wells", added: before)], on: [])
        #expect(wanted.books.isEmpty)
        #expect(wanted.arrivals.isEmpty)

        // And one that merely looked like it is not asked about.
        wanted.add(murderbot())
        wanted.look(in: [audiobook("Défaillances systèmes", by: "Martha Wells", duration: 11_800, added: before)], on: [])
        #expect(wanted.books.count == 1)
        #expect(wanted.arrivals.isEmpty)
    }

    @Test("One that may be it is asked about once, and stays wanted until the answer")
    func doubt() throws {
        wanted.add(murderbot())
        let book = audiobook("Défaillances systèmes", by: "Martha Wells", duration: 11_800)
        wanted.look(in: [book], on: [])
        let arrival = try #require(wanted.arrivals.first)
        #expect(!arrival.isSure)
        #expect(wanted.books.count == 1)

        wanted.decline(arrival)
        wanted.look(in: [book], on: [])
        #expect(wanted.arrivals.isEmpty)
        #expect(wanted.books.count == 1)

        wanted.undoDecline(arrival)
        wanted.confirm(try #require(wanted.arrivals.first))
        #expect(wanted.arrivals.first?.isSure == true)
        #expect(wanted.books.isEmpty)
    }

    @Test("The sure one is taken over a doubtful one, wherever each is")
    func sureFirst() throws {
        wanted.add(murderbot())
        let alike = audiobook("All Systems Red and Artificial Condition", by: "Martha Wells")
        let added = Date().timeIntervalSince1970 * 1000
        let json = #"{"id": "li_1", "addedAt": \#(added), "media": {"metadata": {"title": "All Systems Red", "authorName": "Martha Wells"}}}"#
        let item = try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data(json.utf8))
        wanted.look(in: [alike], on: [item])
        #expect(wanted.arrivals.first?.place == .server("li_1"))
        #expect(wanted.arrivals.first?.isSure == true)
    }

    @Test("Files picked for a wanted book are that book, whatever they are called")
    func importedForIt() throws {
        let book = wanted.add(murderbot())
        let imported = audiobook("track 01", by: nil)
        wanted.arrived(book.id, among: [imported])
        #expect(wanted.arrivals.first?.place == .library(imported.id))
        #expect(wanted.arrivals.first?.isSure == true)
    }

    @Test("Several books picked, none of them like it: it stays wanted")
    func importedOthers() {
        let book = wanted.add(murderbot())
        wanted.arrived(book.id, among: [audiobook("Dune", by: "Frank Herbert"), audiobook("Emma", by: "Jane Austen")])
        #expect(wanted.arrivals.isEmpty)
        #expect(wanted.books.count == 1)
    }

    @Test("Deleting the audiobook takes the news back, and only a sure arrival with it")
    func audiobookDeleted() throws {
        wanted.add(murderbot())
        let book = audiobook("Défaillances systèmes", by: "Martha Wells", duration: 11_800)
        wanted.look(in: [book], on: [])
        wanted.forgetArrival(as: book.id)
        wanted.reload()
        #expect(wanted.arrivals.isEmpty)
        #expect(wanted.books.count == 1)

        wanted.look(in: [book], on: [])
        wanted.confirm(try #require(wanted.arrivals.first))
        wanted.forgetArrival(as: book.id)
        wanted.reload()
        #expect(wanted.arrivals.isEmpty)
        #expect(wanted.books.isEmpty)
    }

    @Test("Audiobooks merged into one: that one is the news")
    func merged() {
        wanted.add(murderbot())
        let (part, whole) = (audiobook("All Systems Red", by: "Martha Wells"), audiobook("All Systems Red", by: "Martha Wells"))
        wanted.look(in: [part], on: [])
        wanted.moveArrivals(from: [part.id], to: whole.id)
        wanted.reload()
        #expect(wanted.arrivals.first?.place == .library(whole.id))
    }

    // MARK: - Hardcover

    private func row(_ id: Int, _ title: String, _ author: String) -> HardcoverAPI.WantedRow {
        HardcoverAPI.WantedRow(id: id, bookID: id * 10, title: title, author: author)
    }

    private func held(_ title: String, _ author: String, row: Int? = nil, hasArrived: Bool = false) -> WantedBooks.Held {
        WantedBooks.Held(id: UUID(), identity: BookIdentity(title: title, author: author), row: row, hasArrived: hasArrived)
    }

    @Test("A sync adds what is only on the shelf, and leaves out what the Library has")
    func syncAdds() {
        let (dune, emma, known) = (row(1, "Dune", "Frank Herbert"), row(2, "Emma", "Jane Austen"), row(3, "Witch King", "Martha Wells"))
        let local = held("Witch King", "Martha Wells")
        let changes = WantedBooks.changes(
            shelf: [dune, emma, known], held: [local],
            library: [BookIdentity(title: "Emma", author: "Jane Austen")]
        )
        #expect(changes.added == [dune])
        #expect(changes.matched == [local.id: known])
        #expect(changes.removed.isEmpty)
    }

    @Test("A sync removes what left the shelf, never what was not on it or has just come")
    func syncRemoves() {
        let gone = held("Dune", "Frank Herbert", row: 1)
        let changes = WantedBooks.changes(
            shelf: [],
            held: [gone, held("Emma", "Jane Austen"), held("Witch King", "Martha Wells", row: 3, hasArrived: true)],
            library: []
        )
        #expect(changes.removed == [gone.id])
    }
}
