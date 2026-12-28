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

    init() throws {
        wanted = WantedBooks(store: controller, defaults: try #require(UserDefaults(suiteName: "wanted-\(UUID().uuidString)")))
    }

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

    /// `murderbot`, put on a server just now.
    private func onServer() throws -> AudiobookShelfAPI.Item {
        let added = Date().timeIntervalSince1970 * 1000
        let json = #"{"id": "li_1", "addedAt": \#(added), "media": {"metadata": {"title": "All Systems Red", "authorName": "Martha Wells"}}}"#
        return try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data(json.utf8))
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
        wanted.look(in: [alike], on: [try onServer()])
        #expect(wanted.arrivals.first?.place == .server("li_1"))
        #expect(wanted.arrivals.first?.isSure == true)
    }

    @Test("Gone from its server before it was seen, a book is wanted again, and found if it is imported")
    func serverLosesIt() throws {
        var isOnServer = true
        wanted.isHere = { place in
            if case .server = place { isOnServer } else { true }
        }
        wanted.add(murderbot())
        wanted.look(in: [], on: [try onServer()])
        #expect(wanted.books.isEmpty)
        #expect(wanted.arrivals.first?.place == .server("li_1"))

        isOnServer = false
        #expect(wanted.books.map(\.title) == ["All Systems Red"])
        // Nothing was written: a server that is only out brings its audiobook back.
        wanted.look(in: [], on: [])
        #expect(wanted.arrivals.first?.place == .server("li_1"))

        let imported = audiobook("All Systems Red", by: "Martha Wells")
        wanted.look(in: [imported], on: [])
        #expect(wanted.arrivals.map(\.place) == [.library(imported.id)])
        #expect(wanted.books.isEmpty)
    }

    @Test("A dismissal taken back brings back what Hardcover and the listener had said of the book")
    func restoresWhole() throws {
        var book = murderbot()
        book.hardcoverRowID = 5
        book.declinedIDs = ["li_9"]
        wanted.add(book)
        let came = audiobook("All Systems Red", by: "Martha Wells")
        wanted.look(in: [came], on: [])
        let arrival = try #require(wanted.arrivals.first)
        wanted.dismiss(arrival, as: nil)
        wanted.restore(arrival)
        let record = try #require(wanted.record(book.id))
        #expect(record.hardcoverRowID == 5)
        #expect(record.declinedIDs == ["li_9"])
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
            shelf: [dune, emma, known], before: [], held: [local],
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
            shelf: [], before: [1, 3],
            held: [
                gone, held("Emma", "Jane Austen"), held("Witch King", "Martha Wells", row: 3, hasArrived: true),
                // Never read there: another reader's, or put there since.
                held("Piranesi", "Susanna Clarke", row: 4)
            ],
            library: []
        )
        #expect(changes.removed == [gone.id])
    }

    /// A wanted book that is on somebody's shelf.
    private func shelved(_ title: String, row: Int) -> WantedBook {
        WantedBook(
            title: title, author: "Martha Wells", reason: "Dry.", source: .librarian,
            hardcoverID: row * 10, hardcoverRowID: row
        )
    }

    @Test("Another reader's shelf takes nothing off the list, and the first one's still does once they are back")
    func otherReader() async {
        let (mine, gone) = (wanted.add(shelved("Zyx One", row: 1)), wanted.add(shelved("Zyx Two", row: 2)))
        _ = await wanted.follow { .init(reader: 1, rows: [row(1, "Zyx One", "Martha Wells"), row(2, "Zyx Two", "Martha Wells")]) }
        #expect(Set(wanted.books.map(\.id)) == [mine.id, gone.id])

        _ = await wanted.follow { .init(reader: 2) }
        #expect(Set(wanted.books.map(\.id)) == [mine.id, gone.id])
        #expect(wanted.books.allSatisfy { $0.reason == "Dry." })

        _ = await wanted.follow { .init(reader: 1, rows: [row(1, "Zyx One", "Martha Wells"), row(2, "Zyx Two", "Martha Wells")]) }
        _ = await wanted.follow { .init(reader: 1, rows: [row(1, "Zyx One", "Martha Wells")]) }
        #expect(wanted.books.map(\.id) == [mine.id])
    }

    @Test("A book put on the shelf while it was read is not taken for one that left it")
    func addedMeanwhile() async throws {
        _ = await wanted.follow { .init(reader: 1) }
        let book = shelved("Zyx Three", row: 3)
        _ = await wanted.follow {
            wanted.add(book)
            wanted.knownShelf.rows.insert(3)
            return .init(reader: 1)
        }
        let kept = try #require(wanted.books.first)
        #expect(kept.id == book.id)
        #expect(kept.reason == "Dry.")
        #expect(kept.hardcoverRowID == 3)

        // Known from then on: gone from the next reading, it was taken off.
        _ = await wanted.follow { .init(reader: 1) }
        #expect(wanted.books.isEmpty)
    }

    /// On the shelf under one title, and here under another that is only alike.
    private func alikeArrived() async throws -> (shelf: HardcoverAPI.WantedShelf, book: AudiobookModel, arrival: WantedArrival) {
        var onShelf = row(6, "Zyx Origins: The Horror: The Collected Novellas, Vol. 1", "Dave Gross")
        onShelf.addedAt = yesterday.addingTimeInterval(-24 * 3600)
        let shelf = HardcoverAPI.WantedShelf(reader: 1, rows: [onShelf])
        _ = await wanted.follow { shelf }
        let book = audiobook("Zyx Origins: The Collected Novellas, Volume I (Unabridged)", by: "Dave Gross, Graeme Davis")
        wanted.look(in: [book], on: [])
        let arrival = try #require(wanted.arrivals.first)
        #expect(!arrival.isSure)
        return (shelf, book, arrival)
    }

    @Test("Once answered and seen, a book still on the shelf is not asked about again", arguments: [true, false])
    func answeredOnce(isInLibrary: Bool) async throws {
        let (shelf, book, arrival) = try await alikeArrived()
        // Linked to another book of Hardcover's already, or still on its server: nothing ties it to the shelf's.
        book.hardcover = HardcoverLink(id: 999, title: "Zyx Origins", author: "Dave Gross")
        wanted.confirm(arrival)
        wanted.dismiss(try #require(wanted.arrivals.first), as: isInLibrary ? book : nil)

        for _ in 1...2 {
            _ = await wanted.follow { shelf }
            wanted.reload()
            wanted.look(in: [book], on: [])
            #expect(wanted.arrivals.isEmpty)
            #expect(wanted.books.isEmpty)
        }
        // Off the shelf, there is nothing left to remember.
        _ = await wanted.follow { .init(reader: 1) }
        #expect(wanted.records().isEmpty)
    }

    @Test("What was answered on one device holds once iCloud brings the other's record of the book")
    func answeredElsewhere() async throws {
        let (_, book, arrival) = try await alikeArrived()
        var twin = arrival.wanted
        twin.id = UUID()
        twin.declinedIDs = ["li_9"]
        // Older, so it is the one that stays.
        twin.addedAt = twin.addedAt.addingTimeInterval(-60)
        wanted.dismiss(arrival, as: nil)
        controller.context.insert(WantedBookModel(twin))

        wanted.reload()
        wanted.look(in: [book], on: [])
        #expect(wanted.records().map(\.id) == [twin.id])
        #expect(wanted.records().first?.declinedIDs == ["li_9"])
        #expect(wanted.arrivals.isEmpty)
        #expect(wanted.books.isEmpty)
    }

    @Test("Seen, then gone from its server or wanted anew, a book is on the list again")
    func seenThenWanted() async throws {
        let (_, _, arrival) = try await alikeArrived()
        wanted.dismiss(arrival, as: nil)
        wanted.isHere = { _ in false }
        #expect(wanted.books.map(\.id) == [arrival.id])

        wanted.isHere = { _ in true }
        #expect(wanted.books.isEmpty)
        var again = arrival.wanted
        (again.id, again.addedAt) = (UUID(), Date())
        wanted.add(again)
        #expect(wanted.books.map(\.id) == [again.id])
        #expect(wanted.records().count == 1)
    }

    @Test("A shelf that cannot be read changes nothing")
    func unreadable() async {
        wanted.add(shelved("Zyx Four", row: 4))
        wanted.knownShelf = .init(reader: 1, rows: [4])
        let isRead = await wanted.follow { throw URLError(.timedOut) }
        #expect(!isRead)
        #expect(wanted.books.count == 1)
        #expect(wanted.knownShelf.rows == [4])
    }
}
