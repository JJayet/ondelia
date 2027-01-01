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

    @Test("One finished and then deleted is not offered, by its name or from a server, and ChatGPT is not told of it")
    @MainActor
    func deletedSinceFinished() async throws {
        let (gone, kept) = (AudiobookModel(title: "Circe", author: "Madeline Miller", duration: 100), AudiobookModel(title: "Emma", duration: 100))
        let log = [
            ListeningSessionModel(book: gone, finishedBook: true), ListeningSessionModel(book: kept, finishedBook: true),
            ListeningSessionModel(book: AudiobookModel(title: "Piranesi", duration: 100), seconds: 60)
        ]
        let identities = LibrarianShelf.gone(from: log, library: [kept.id])
        #expect(identities == [BookIdentity(title: "Circe", author: "Madeline Miller")])

        let shelf = LibrarianShelf(books: [book("Circe", by: "Madeline Miller"), book("Dune")], gone: identities)
        #expect(shelf.eligible(offered: []).map(\.id) == ["Dune"])
        let elsewhere = LibrarianAnswer.Book.elsewhere(title: "Circe: A Novel", author: "Madeline Miller", duration: 0)
        for (offer, books) in [(elsewhere, []), (elsewhere, shelf.books), (.shelf("Circe"), shelf.books)] {
            let request = LibrarianRequest(message: "Tired", shelf: LibrarianShelf(books: books, gone: identities))
            #expect(try LibrarianAnswer(say: "Here.", book: offer).checked(for: request).book == nil)
        }

        let request = LibrarianRequest(message: "Tired", shelf: LibrarianShelf(books: [book("Dune")], gone: identities))
        _ = try await ChatGPTLibrarian(language: "French") { question in
            #expect(question.instructions.contains("Dune"))
            #expect(!question.instructions.contains("Circe"))
            return "Rest."
        }.answer(request)
    }

    @Test("A finished one is recognized without its volume, its subtitle or its author; the next volume is not it", arguments: [
        ("This Inevitable Ruin (Book 7)", "Matt Dinniman", "This Inevitable Ruin", true),
        ("Red Rising: Golden Son", "Pierce Brown", "Red Rising", true),
        ("Circe", nil, "Circe", true),
        ("Red Rising", "Pierce Brown", "Red Rising: Golden Son", false),
        ("Mistborn", "Brandon Sanderson", "Mistborn, Book 2", false),
        ("Dune", "Frank Herbert", "Dune Messiah", false)
    ])
    func finishedByAnotherName(finished: String, author: String?, title: String, isRefused: Bool) throws {
        let shelf = LibrarianShelf(books: [book(finished, by: author, progress: .finished)])
        let request = LibrarianRequest(message: "Tired", shelf: shelf)
        let offer = LibrarianAnswer.Book.elsewhere(title: title, author: author ?? "Madeline Miller", duration: 0)
        #expect(try (LibrarianAnswer(say: "Here.", book: offer).checked(for: request).book == nil) == isRefused)
    }

    @Test("Stopped in the closing credits is as good as finished", arguments: [
        (35_760.0, ShelfBook.Progress.finished), (18_000, .underway(0.5)), (0, .notStarted)
    ])
    @MainActor
    func stoppedInCredits(position: Double, progress: ShelfBook.Progress) {
        let audiobook = AudiobookModel(title: "Dune", duration: 36_000)
        audiobook.currentPosition = position
        #expect(ShelfBook(audiobook, series: nil).progress == progress)
    }

    @Test("The place in a series is said of the one it counts, whatever Collection holds the audiobook")
    @MainActor
    func placeOfItsOwnSeries() {
        let audiobook = AudiobookModel(title: "Caliban’s War", duration: 36_000)
        audiobook.hardcover = HardcoverLink(
            id: 1, title: "Caliban’s War", author: "James S. A. Corey", seriesName: "The Expanse", seriesPosition: 2
        )
        #expect(ShelfBook(audiobook, series: "Universe").series == ["the expanse", "universe"])
        #expect(ShelfBook(audiobook, series: "Universe").placeInSeries == "the expanse, 2")
        #expect(ShelfBook(audiobook, series: "The Expanse").series == ["the expanse"])
        #expect(ShelfBook(audiobook, series: nil).placeInSeries == "the expanse, 2")
        audiobook.hardcover?.seriesPosition = nil
        #expect(ShelfBook(audiobook, series: "Universe").placeInSeries == "universe")
    }

    @Test("One its server says is finished is, in the Library or not", arguments: [true, false])
    @MainActor
    func finishedOnServer(isFinished: Bool) throws {
        let json = #"{"id": "1", "media": {"metadata": {"title": "Dune"}, "duration": 36000}}"#
        let item = try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data(json.utf8))
        let books = [
            ShelfBook(item, isFinished: isFinished),
            ShelfBook(AudiobookModel(title: "Emma", duration: 36_000), series: nil, isFinished: isFinished)
        ]
        #expect(books.map(\.progress) == Array(repeating: isFinished ? .finished : .notStarted, count: 2))
        #expect(books.allSatisfy { $0.isListened == isFinished })
    }

    @Test("A series is followed from the Library to a server that names it otherwise")
    func seriesByAnotherName() {
        // Hardcover's name for it, then the server's, which its Collection has.
        var finished = book("Foundation", series: "foundation", 1, progress: .finished)
        finished.series.append("fondation")
        let shelf = LibrarianShelf(books: [finished, book("Fondation et Empire", series: "fondation", 2)])
        #expect(shelf.eligible(offered: []).map(\.title) == ["Fondation et Empire"])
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
        // The place goes with the series that says it.
        #expect(ShelfBook.seriesNames(ShelfBook.placedFirst("Universe, The Expanse #2")) == ["the expanse", "universe"])
        #expect(ShelfBook.placedFirst("The Expanse #2, Universe") == "The Expanse #2, Universe")
    }

    @Test("Fetched through one of its series, an audiobook of a server says its place in that one", arguments: [
        (#""7""#, "other, 7"), ("null", "the expanse, 2")
    ])
    func placeInTheSeriesFetched(sequence: String, place: String) throws {
        let json = #"{"id": "1", "media": {"metadata": {"title": "Caliban’s War", "#
            + #""seriesName": "Universe, The Expanse #2, Other #7", "series": {"id": "s", "name": "Other", "sequence": "#
            + sequence + "}}}}"
        let book = ShelfBook(try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data(json.utf8)))
        #expect(book.placeInSeries == place)
        #expect(Set(book.series) == ["universe", "the expanse", "other"] && book.series.count == 3)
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
