import AudiobookShelfClient
import Foundation
@testable import Isora
import LibraryModels
import Testing

@Suite("The Librarian: which audiobooks, and what an answer may hold")
struct LibrarianShelfTests {
    private func book(
        _ title: String, by author: String? = nil, series: String? = nil, _ position: Double? = nil,
        genres: [String] = [], progress: ShelfBook.Progress = .notStarted
    ) -> ShelfBook {
        ShelfBook(
            id: title, title: title, author: author, duration: 36_000, series: series.map { [$0] } ?? [],
            position: position, genres: genres, progress: progress, isListened: progress != .notStarted
        )
    }

    private func offered(_ books: [ShelfBook], playing: String? = nil, already: Set<String> = []) -> Set<String> {
        Set(LibrarianShelf(books: books, currentID: playing).eligible(offered: already).map(\.id))
    }

    @Test("Never the one playing, a finished one, one already offered, or another edition of them")
    func leavesOut() {
        let books = [
            book("Dune", by: "Frank Herbert", progress: .underway(0.4)),
            book("Dune (Unabridged)", by: "Frank Herbert"),
            book("Emma", by: "Jane Austen", progress: .finished),
            book("Persuasion", by: "Jane Austen"),
            book("Piranesi", by: "Susanna Clarke")
        ]
        #expect(offered(books, playing: "Dune", already: ["Persuasion"]) == ["Piranesi"])
    }

    @Test("A series is entered at its first volume, and followed from the last one finished")
    func series() {
        let books = [
            book("Red Rising", series: "red rising", 1, progress: .finished),
            book("Golden Son", series: "red rising", 2),
            book("Morning Star", series: "red rising", 3),
            book("Leviathan Wakes", series: "the expanse", 1),
            book("Caliban’s War", series: "the expanse", 2),
            // No place in its series is known: it may be midway.
            book("Some Volume", series: "a series")
        ]
        #expect(offered(books) == ["Golden Son", "Leviathan Wakes"])
    }

    @Test("What was asked for comes first, accents or not")
    func shortlist() {
        let shelf = LibrarianShelf(books: [
            book("A Long War", genres: ["History"]),
            book("The Little Robot", genres: ["Comédie"])
        ])
        let titles = shelf.shortlist(matching: ["comedie"], offered: [], limit: 1, nudge: { 0 }).map(\.title)
        #expect(titles == ["The Little Robot"])
    }

    @Test("A server's series list gives its names and the first place")
    func seriesList() {
        #expect(ShelfBook.seriesNames("The Expanse #2.5, Other #5") == ["the expanse", "other"])
        #expect(ShelfBook.firstPosition("The Expanse #2.5, Other #5") == 2.5)
        #expect(ShelfBook.seriesNames("").isEmpty)
    }

    // MARK: - Answers

    private var request: LibrarianRequest {
        LibrarianRequest(
            message: "Tired",
            shelf: LibrarianShelf(
                books: [
                    book("Dune", by: "Frank Herbert", progress: .underway(0.4)), book("Emma", by: "Jane Austen"),
                    book("Piranesi", by: "Susanna Clarke"), book("Piranesi (Unabridged)", by: "Susanna Clarke"),
                    book("Circe", by: "Madeline Miller", progress: .finished)
                ],
                currentID: "Dune"
            ),
            offered: ["Piranesi"], offeredElsewhere: [BookIdentity(title: "All Systems Red", author: "Martha Wells")],
            tastes: ["No fantasy"]
        )
    }

    @Test("The one playing, a finished one and one offered before are not offered, whoever says so", arguments: [
        "Dune", "Circe", "Piranesi", "Piranesi (Unabridged)", "Unknown"
    ])
    func refusesBooks(id: String) throws {
        let answer = try LibrarianAnswer(say: "Here.", book: .shelf(id), why: "Because.").checked(for: request)
        #expect(answer.book == nil)
        #expect(answer.why.isEmpty)
    }

    @Test("Nor by their names, or when the listener does not have them")
    func refusesNames() throws {
        let books = [("Circe", "Madeline Miller"), ("All Systems Red: The Murderbot Diaries, Book 1", "Martha Wells")]
        for (title, author) in books {
            let answer = try LibrarianAnswer(say: "Here.", book: .elsewhere(title: title, author: author, duration: 0))
                .checked(for: request)
            #expect(answer.book == nil)
        }
    }

    @Test("A book the listener has is offered as theirs")
    func recognizesOwned() throws {
        let owned = try LibrarianAnswer(say: "Here.", book: .elsewhere(title: "Emma: A Novel", author: "Jane Austen", duration: 0))
            .checked(for: request)
        #expect(owned.book == .shelf("Emma"))
        let other = try LibrarianAnswer(say: "Here.", book: .elsewhere(title: "Persuasion", author: " ", duration: 0))
            .checked(for: request)
        #expect(other.book == .elsewhere(title: "Persuasion", author: nil, duration: 0))
    }

    @Test("Three different replies at most, and a taste noted once")
    func trims() throws {
        let answer = try LibrarianAnswer(say: " Yes. ", replies: ["Shorter", "shorter", "", "Darker", "A true story", "Another"], taste: "no fantasy")
            .checked(for: request)
        #expect(answer.say == "Yes.")
        #expect(answer.replies == ["Shorter", "Darker", "A true story"])
        #expect(answer.taste == nil)
        let long = "Books that are short and not too sad"
        #expect(try LibrarianAnswer(say: "Yes.", taste: long).checked(for: request).taste == nil)
        #expect(throws: LibrarianFailure.unreadable) { try LibrarianAnswer(say: " ").checked(for: request) }
    }

    // MARK: - Distress

    @Test("Someone who speaks of dying or of hurting themselves is heard", arguments: [
        "J’ai envie d’en finir avec la vie", "je ne veux plus vivre", "J'ai des idées suicidaires", "I want to die", "I'm going to kill myself"
    ])
    func hearsDistress(message: String) { #expect(Distress.isVoiced(in: message)) }

    @Test("Ordinary words are not mistaken for it", arguments: [
        "Mon chef va me tuer", "Une histoire de suicide", "I hurt myself running", "A suicidal detective", "J'ai envie d'en finir avec ce livre"
    ])
    func ordinaryWords(message: String) { #expect(!Distress.isVoiced(in: message)) }

    @Test("The 3114 is France’s")
    func helpline() {
        #expect(Distress.answer(region: .france).contains("3114"))
        #expect(!Distress.answer(region: .unitedStates).contains("3114"))
    }
}
