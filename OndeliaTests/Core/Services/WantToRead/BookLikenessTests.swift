import Foundation
@testable import Isora
import Testing

@Suite("Whether two names stand for one book")
struct BookLikenessTests {
    private func likeness(
        _ title: String, _ author: String?, _ duration: TimeInterval = 0,
        vs otherTitle: String, _ otherAuthor: String?, _ otherDuration: TimeInterval = 0
    ) -> BookLikeness {
        BookLikeness(
            BookIdentity(title: title, author: author, duration: duration),
            BookIdentity(title: otherTitle, author: otherAuthor, duration: otherDuration)
        )
    }

    @Test("The same title and author are the same book, however they are written", arguments: [
        ("The Final Empire", "Brandon Sanderson", "Final Empire", "Sanderson, Brandon"),
        ("L'Épouvanteur", "Joseph Delaney", "l’epouvanteur", "joseph delaney"),
        ("All Systems Red: The Murderbot Diaries, Book 1", "Martha Wells", "All Systems Red", "Martha Wells"),
        ("Tress of the Emerald Sea: A Novel", "Brandon Sanderson", "Tress of the Emerald Sea", "Brandon Sanderson"),
        ("Red Rising (Unabridged)", "Pierce Brown", "Red Rising", "Pierce Brown, Tim Gerard Reynolds"),
        ("The Hobbit", "J. R. R. Tolkien", "The Hobbit", "J.R.R. Tolkien"),
        ("Dungeon Crawler Carl", "Matt Dinniman", "Dungeon Crawler Carl, Book 1", "Matt Dinniman")
    ])
    func same(title: String, author: String, otherTitle: String, otherAuthor: String) {
        #expect(likeness(title, author, vs: otherTitle, otherAuthor) == .same)
    }

    @Test("Another author or another volume is another book", arguments: [
        ("It", "Stephen King", "It", "Alexa Chung"),
        ("Mistborn, Book 2", "Brandon Sanderson", "Mistborn (Tome 3)", "Brandon Sanderson"),
        ("Dune", "Frank Herbert", "Emma", "Jane Austen")
    ])
    func different(title: String, author: String, otherTitle: String, otherAuthor: String) {
        #expect(likeness(title, author, vs: otherTitle, otherAuthor) == .different)
    }

    @Test("What is only alike is a doubt, and says why")
    func doubts() {
        #expect(likeness("Dune", nil, vs: "Dune", "Frank Herbert") == .maybe(.title))
        #expect(likeness("Dune", "Frank Herbert", vs: "Dune Messiah", "Frank Herbert") == .maybe(.title))
        #expect(likeness("Mistborn", "Brandon Sanderson", vs: "Mistborn, tome 2", "Brandon Sanderson") == .maybe(.title))
        // A series before its title, or a title before its subtitle: only the length can tell.
        #expect(likeness("Red Rising", "Pierce Brown", vs: "Red Rising: Golden Son", "Pierce Brown") == .maybe(.title))
        #expect(
            likeness("All Systems Red", "Martha Wells", 11_700, vs: "All Systems Red: Murderbot", "Martha Wells", 11_800) == .same
        )
        // A translation: only the author and about the length are left.
        #expect(
            likeness("All Systems Red", "Martha Wells", 11_700, vs: "Défaillances systèmes", "Martha Wells", 12_600)
                == .maybe(.length)
        )
        #expect(
            likeness("All Systems Red", "Martha Wells", 11_700, vs: "Witch King", "Martha Wells", 50_000) == .different
        )
    }

    @Test("A length nobody knows proves nothing, and neither does an author nobody knows")
    func unknowns() {
        #expect(likeness("All Systems Red", "Martha Wells", vs: "Witch King", "Martha Wells", 50_000) == .different)
        #expect(likeness("Dune", nil, 1000, vs: "Emma", nil, 1000) == .different)
        #expect(likeness("", "Martha Wells", vs: "", "Martha Wells") == .different)
    }

    @Test("Looked for in an index, a book finds the same ones as compared with each, in the same order")
    func index() {
        let authors = ["Martha Wells", "Wells, Martha", "Frank Herbert", nil, "Jane Austen and Martha Wells"]
        let titles = [
            "All Systems Red", "All Systems Red: Book 1", "Dune", "Dune Messiah", "Emma", "", "Dune (Tome 2)", "Red Systems"
        ]
        let books = authors.enumerated().flatMap { place, author in
            titles.enumerated().map { number, title in
                BookIdentity(
                    title: title, author: author, duration: number.isMultiple(of: 2) ? 10_000 : 0,
                    hardcoverID: (place + number).isMultiple(of: 7) ? number : nil
                )
            }
        }
        let index = BookIndex(books, by: { $0 })
        for book in books {
            let found = index.near(book).filter { BookLikeness(book, $0) != .different }
            #expect(found == books.filter { BookLikeness(book, $0) != .different })
        }
        #expect(index.near(BookIdentity(title: "Piranesi", author: "Susanna Clarke")).isEmpty)
    }

    @Test("Hardcover's id settles it")
    func hardcoverID() {
        #expect(BookLikeness(
            BookIdentity(title: "All Systems Red", hardcoverID: 7), BookIdentity(title: "Défaillances systèmes", hardcoverID: 7)
        ) == .same)
    }

    @Test("A title keeps what tells it apart", arguments: [
        ("The Way of Kings", ["way", "of", "kings"], nil),
        ("Le Problème à trois corps — Tome 1", ["probleme", "a", "trois", "corps"], 1),
        ("1984", ["1984"], nil),
        ("It", ["it"], nil),
        ("Season 2", ["season", "2"], 2)
    ] as [(String, [String], Int?)])
    func titleKeys(title: String, words: [String], volume: Int?) {
        let key = TitleKey(title)
        #expect(key.words == words)
        #expect(key.volume == volume)
        #expect(key.subtitle.isEmpty)
    }
}
