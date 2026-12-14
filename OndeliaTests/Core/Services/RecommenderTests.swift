import Foundation
import Testing
@testable import Isora

@Suite("Recommendations")
@MainActor
struct RecommenderTests {
    private func item(_ id: String, _ title: String, author: String, series: String = "", genres: [String] = []) throws -> AudiobookShelfAPI.Item {
        let genres = genres.map { "\"\($0)\"" }.joined(separator: ",")
        let json = #"{"id":"\#(id)","media":{"metadata":{"title":"\#(title)","authorName":"\#(author)","seriesName":"\#(series)","description":"<p>A <b>blurb</b></p>","genres":[\#(genres)]}}}"#
        return try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data(json.utf8))
    }

    private func book(_ title: String, author: String = "Pierce Brown", at position: Double = 0, finished: Bool = false, played: Double = 0) -> AudiobookModel {
        let book = AudiobookModel(title: title, author: author, duration: 36_000, currentPosition: position, isFinished: finished)
        book.lastPlayed = Date(timeIntervalSince1970: played)
        return book
    }

    @Test("A two-minute sample is neither history nor a book to continue")
    func samples() {
        let sampled = book("The Final Empire", author: "Brandon Sanderson", at: 120, played: 200)
        let listened = book("Iron Gold", at: 9_000, played: 100)

        let history = Recommender.history([sampled, listened])

        #expect(history.map(\.title) == ["Iron Gold"])
        #expect(Recommender.resume(history)?.candidate.title == "Iron Gold")
    }

    @Test("Next in a series: the volume after the furthest finished one, never an earlier one")
    func nextInSeries() {
        let first = book("Red Rising")
        let second = book("Golden Son", finished: true, played: 100)
        let third = book("Morning Star")
        let series = CollectionModel(name: "Red Rising", hardcoverSeriesID: 7, bookIDs: [first.id, second.id, third.id])

        let pick = Recommender.nextInSeries(books: [first, second, third], collections: [series])

        #expect(pick?.candidate.title == "Morning Star")
        #expect(pick?.kind == .nextInSeries)
    }

    @Test("A series whose furthest volume is underway has no next pick: that is the book to continue")
    func seriesUnderway() {
        let second = book("Golden Son", finished: true, played: 100)
        let third = book("Morning Star", at: 9_000, played: 200)
        let fourth = book("Iron Gold")
        let series = CollectionModel(name: "Red Rising", hardcoverSeriesID: 7, bookIDs: [second.id, third.id, fourth.id])

        #expect(Recommender.nextInSeries(books: [second, third, fourth], collections: [series]) == nil)
    }

    @Test("Something different: none of the history's authors or series, nothing started")
    func differentShortlist() throws {
        let listened = book("Leviathan Wakes", author: "James S. A. Corey", at: 9_000)
        let sampled = book("The Final Empire", author: "Brandon Sanderson", at: 120)
        let series = CollectionModel(name: "The Expanse", hardcoverSeriesID: 3, bookIDs: [listened.id])
        let server = [
            try item("1", "Dune", author: "Frank Herbert"),
            try item("2", "Memory's Legion", author: "James S. A. Corey"),
            try item("3", "Tiamat's Wrath", author: "Someone Else", series: "The Expanse #8"),
            try item("4", "The Final Empire [Abridged]", author: "Brandon Sanderson, GraphicAudio"),
        ]

        let shortlist = Recommender.differentShortlist(
            books: [listened, sampled],
            collections: [series],
            server: server,
            excluding: []
        )

        #expect(shortlist.map(\.id) == ["1"])
    }

    @Test("The prompt shows how far each book got and strips the blurb's HTML")
    func prompt() throws {
        let played = AudiobookModel(title: "Leviathan Wakes", author: "James S. A. Corey", duration: 4000, currentPosition: 1000)
        let candidate = Recommender.Candidate(try item("1", "Dune", author: "Frank Herbert", genres: ["Sci-Fi"]))

        let prompt = Recommender.prompt(history: [played], shortlist: [candidate])

        #expect(prompt.contains("- Leviathan Wakes by James S. A. Corey (25% listened)"))
        #expect(prompt.contains("1. Dune by Frank Herbert [Sci-Fi]: "))
        #expect(!prompt.contains("<b>"))
        #expect(!candidate.blurb.contains("<"))
    }

    @Test("A series is entered at its first volume; a listened series is matched by name, not by part of it")
    func seriesOpeners() throws {
        let listened = book("It", author: "Stephen King", at: 9_000)
        let series = CollectionModel(name: "It", hardcoverSeriesID: 9, bookIDs: [listened.id])
        let server = [
            try item("1", "Leviathan Wakes", author: "James S. A. Corey", series: "The Expanse #1"),
            try item("2", "Caliban's War", author: "James S. A. Corey", series: "The Expanse #2"),
            try item("3", "Kitchen Confidential", author: "Anthony Bourdain", series: "Kitchen Tales #1"),
            try item("4", "It: Part Two", author: "Someone Else", series: "It #2, Other #1"),
        ]

        let shortlist = Recommender.differentShortlist(books: [listened], collections: [series], server: server, excluding: [])

        #expect(Set(shortlist.map(\.id)) == ["1", "3"])
    }

    @Test("Offering picks reads the server catalogue only when the Library has nothing to offer")
    func hasPicks() {
        let listened = book("Leviathan Wakes", author: "James S. A. Corey", finished: true)
        var asked = false

        #expect(Recommender.hasPicks(books: [listened, book("Dune")]) { asked = true; return false })
        #expect(!asked)
        #expect(Recommender.hasPicks(books: [listened]) { asked = true; return true })
        #expect(asked)
        #expect(!Recommender.hasPicks(books: [book("Dune", at: 120)]) { true })
    }

    @Test("Too few books by other authors: the history's authors fill the shortlist after them")
    func authorsLetBackIn() throws {
        let listened = book("Leviathan Wakes", author: "James S. A. Corey", at: 9_000)
        let server = [try item("1", "Dune", author: "Frank Herbert"), try item("2", "Memory's Legion", author: "James S. A. Corey")]

        let shortlist = Recommender.differentShortlist(books: [listened], collections: [], server: server, excluding: [], atLeast: 2)

        #expect(shortlist.map(\.id) == ["1", "2"])
    }

    @Test("Nothing to continue and no series: three picks, even without the model's")
    func alwaysThree() async throws {
        let finished = book("Leviathan Wakes", author: "James S. A. Corey", finished: true)
        let server = try (1...5).map { try item("\($0)", "Book \($0)", author: "Author \($0)") }

        let reply = try await Recommender.recommend(books: [finished], collections: [], server: server, useModel: false)
        let picks = reply.picks

        #expect(picks.count == 3)
        #expect(Set(picks.map(\.id)).count == 3)
        #expect(reply.intro == Recommender.Librarian.greeting)
    }

    @Test("A book both in the Library and on the server is one pick, not two")
    func sameTitleOnce() async throws {
        let finished = book("Leviathan Wakes", author: "James S. A. Corey", finished: true)
        let local = book("All Systems Red", author: "Martha Wells")
        let server = try [item("1", "All Systems Red", author: "Martha Wells"), item("2", "Dune", author: "Frank Herbert")]

        let reply = try await Recommender.recommend(books: [finished, local], collections: [], server: server, useModel: false)

        #expect(reply.picks.map(\.candidate.title).sorted() == ["All Systems Red", "Dune"])
    }

    @Test("An answer the model suggested searches the whole library for its keywords")
    func askFindsKeywords() throws {
        let listened = book("He Who Fights with Monsters", author: "Shirtaloon", at: 9_000)
        let json = { (id: String, title: String, genres: String, blurb: String) in
            #"{"id":"\#(id)","media":{"metadata":{"title":"\#(title)","authorName":"A\#(id)","genres":[\#(genres)],"description":"\#(blurb)"}}}"#
        }
        let server = try [
            json("1", "Legends & Lattes", #""Fantasy","Cozy""#, "An orc opens a coffee shop."),
            json("2", "Grim War", #""Fantasy""#, "A dark and bloody siege."),
            json("3", "Beware of Chicken", #""LitRPG""#, "A cosy cultivation story on a farm."),
        ].map { try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data($0.utf8)) }
        let ask = Recommender.Suggestion(label: "Plus douillet", keywords: ["cozy", "Cosy", "wholesome"])

        let shortlist = Recommender.shortlist(for: .base, ask: ask, books: [listened], collections: [], server: server, excluding: [], atLeast: 1)

        #expect(Set(shortlist.map(\.id)) == ["1", "3"])
    }

    @Test("A turned-down book is never picked again")
    func rejected() async throws {
        let finished = book("Leviathan Wakes", author: "James S. A. Corey", finished: true)
        let server = try (1...5).map { try item("\($0)", "Book \($0)", author: "Author \($0)") }

        let reply = try await Recommender.recommend(
            books: [finished], collections: [], server: server, rejected: ["1", "2"], useModel: false
        )

        #expect(Set(reply.picks.map(\.id)) == ["3", "4", "5"])
    }

    @Test("Shorter keeps what fits an evening or two; Same World stays with the listener's authors")
    func moods() throws {
        let listened = book("Leviathan Wakes", author: "James S. A. Corey", at: 9_000)
        let json = { (id: String, title: String, author: String, hours: Double) in
            #"{"id":"\#(id)","media":{"duration":\#(hours * 3600),"metadata":{"title":"\#(title)","authorName":"\#(author)"}}}"#
        }
        let server = try [
            json("1", "Dune", "Frank Herbert", 21),
            json("2", "The Old Man and the Sea", "Ernest Hemingway", 2.7),
            json("3", "Memory's Legion", "James S. A. Corey", 12),
        ].map { try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data($0.utf8)) }

        let shorter = Recommender.shortlist(for: .shorter, books: [listened], collections: [], server: server, excluding: [], atLeast: 1)
        let sameWorld = Recommender.shortlist(for: .sameWorld, books: [listened], collections: [], server: server, excluding: [], atLeast: 1)

        #expect(shorter.map(\.id) == ["2"])
        #expect(sameWorld.map(\.id) == ["3"])
    }

    @Test("The thread keeps a week, says an opening once, and remembers what was turned down")
    func thread() throws {
        let defaults = try #require(UserDefaults(suiteName: "RecommenderTests.thread"))
        defaults.removePersistentDomain(forName: "RecommenderTests.thread")
        let thread = LibraireThread(defaults: defaults)

        thread.record(speaker: "Tom", reply: nil, line: "Hello", picks: [], at: Date().addingTimeInterval(-8 * 86_400))
        thread.record(speaker: "Tom", reply: nil, line: "Hello", picks: [])
        thread.record(speaker: "Tom", reply: nil, line: "Hello", picks: [])
        thread.record(speaker: "Tom", reply: "Shorter", line: "Short ones", picks: [])
        thread.reject("1")
        thread.reject("1")

        let reread = LibraireThread(defaults: defaults)
        #expect(reread.entries.map(\.line) == ["Hello", "Short ones"])
        #expect(reread.exchanges.map(\.request) == ["Shorter"])
        #expect(reread.rejected == ["1"])
    }

    @Test("After a series volume: the next one first, then a book alike, then a breather")
    func directions() throws {
        let first = book("Red Rising", finished: true, played: 100)
        let second = book("Golden Son")
        let series = CollectionModel(name: "Red Rising", hardcoverSeriesID: 7, bookIDs: [first.id, second.id])
        let breather = try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data(
            #"{"id":"9","media":{"duration":7200,"metadata":{"title":"A Short One","authorName":"Someone"}}}"#.utf8
        ))
        let long = try item("8", "Dune", author: "Frank Herbert")

        let picks = Recommender.directions(books: [first, second], collections: [series], server: [long, breather])

        #expect(picks.map(\.candidate.title) == ["Golden Son", "Dune", "A Short One"])
    }

    @Test("The prompt carries the conversation, cut to the last turns")
    func conversationPrompt() throws {
        let played = AudiobookModel(title: "Leviathan Wakes", author: "James S. A. Corey", duration: 4000, currentPosition: 1000)
        let candidate = Recommender.Candidate(try item("1", "Dune", author: "Frank Herbert"))
        let earlier = (1...5).map { Recommender.Exchange(request: "ask \($0)", reply: "answer \($0)") }
        let conversation = Recommender.Conversation(mood: .darker, already: [], earlier: earlier)

        let prompt = Recommender.prompt(history: [played], shortlist: [candidate], conversation: conversation)

        #expect(!prompt.contains("ask 2"))
        #expect(prompt.contains("Listener: ask 3\nYou: answer 3"))
        #expect(prompt.contains("The listener now asks: Something darker.\n\nAnswer in "))
    }
}
