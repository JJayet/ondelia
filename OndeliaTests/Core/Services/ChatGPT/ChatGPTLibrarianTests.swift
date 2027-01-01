import Foundation
@testable import Isora
import Synchronization
import Testing

@Suite("ChatGPT: what is asked, and what is made of the answer")
struct ChatGPTLibrarianTests {
    private let shelf = LibrarianShelf(books: [
        ShelfBook(id: "piranesi", title: "Piranesi", author: "Susanna Clarke", blurb: "A house with a tide in it."),
        ShelfBook(id: "dune", title: "Dune", author: "Frank Herbert", duration: 72_000, progress: .underway(0.4), isListened: true)
    ], currentID: "dune")

    private func answer(_ text: String, to request: LibrarianRequest) async throws -> (LibrarianAnswer, ChatGPTAPI.Question) {
        let asked = Mutex<ChatGPTAPI.Question?>(nil)
        let mind = ChatGPTLibrarian(language: "French") { question in
            asked.withLock { $0 = question }
            return text
        }
        let answer = try await mind.answer(request).checked(for: request)
        return (answer, try #require(asked.withLock { $0 }))
    }

    @Test("It is told the books and how far they are, and nothing the listener did not say yes to")
    func question() async throws {
        let request = LibrarianRequest(
            message: "Tired", earlier: [.init(listener: "Hi", librarian: "How are you?")], shelf: shelf,
            offeredElsewhere: [BookIdentity(title: "Emma", author: "Jane Austen")], tastes: ["No zombies"], wanted: ["The Martian, Andy Weir"]
        )
        let (_, question) = try await answer(#"{"say": "Rest."}"#, to: request)
        #expect(question.messages == [
            .init(role: .user, text: "Hi"), .init(role: .assistant, text: "How are you?"), .init(role: .user, text: "Tired")
        ])
        for line in [
            "1. Dune, Frank Herbert | 20h | 40% heard", "2. Piranesi, Susanna Clarke | ? | not started", "No zombies",
            "The Martian, Andy Weir", "Emma, Jane Austen", "They are listening to Dune, Frank Herbert.", "Nothing waits in their “Up Next”.", "now offer a book", "in French"
        ] { #expect(question.instructions.contains(line)) }
        #expect(!question.instructions.contains("tide"))
    }

    @Test("It is told the place of each in its series, and to follow the order")
    func series() async throws {
        let shelf = LibrarianShelf(books: [
            ShelfBook(id: "1", title: "Caliban’s War", series: ["the expanse"], position: 2),
            ShelfBook(id: "2", title: "The Churn", series: ["the expanse", "novellas"], position: 0.5),
            ShelfBook(id: "3", title: "Some Volume", series: ["a series"])
        ])
        let (_, question) = try await answer(#"{"say": "Rest."}"#, to: LibrarianRequest(message: "Tired", shelf: shelf))
        for line in [
            "1. Caliban’s War | ? | not started | the expanse, 2\n", "2. The Churn | ? | not started | the expanse, 0.5\n",
            "3. Some Volume | ? | not started | a series\n", "A series goes in order"
        ] { #expect(question.instructions.contains(line)) }
    }

    @Test("Of a library that does not fit, it is told the last ones heard and what fits the words, and that there are more")
    func largeLibrary() {
        let heard = (0..<300).map {
            ShelfBook(
                id: "heard \($0)", title: "Heard \($0)", progress: .finished, isListened: true,
                lastPlayed: Date(timeIntervalSince1970: Double($0))
            )
        }
        let others = (0..<900).map { ShelfBook(id: "other \($0)", title: "Other \($0)", blurb: $0 == 777 ? "A lighthouse." : "") }
        let request = LibrarianRequest(message: "Something with a lighthouse", shelf: LibrarianShelf(books: heard + others))
        let books = ChatGPTLibrarian.books(of: request)
        #expect(books.count == ChatGPTLibrarian.bookLimit && Set(books.map(\.id)).count == books.count)
        #expect(books.first?.id == "heard 299" && books.filter(\.isListened).count == ChatGPTLibrarian.historyLimit)
        #expect(books[ChatGPTLibrarian.historyLimit].id == "other 777")
        #expect(ChatGPTLibrarian.books(of: LibrarianRequest(message: "Tired", shelf: shelf)).map(\.id) == ["dune", "piranesi"])
    }

    @Test("A book that cannot be offered is asked for again, once, without saying why")
    func refused() async throws {
        let asked = Mutex<[String]>([])
        func answer(_ texts: [String]) async throws -> LibrarianAnswer {
            asked.withLock { $0 = [] }
            return try await ChatGPTLibrarian(language: "French") { question in
                asked.withLock { asked in
                    asked.append(question.instructions)
                    return texts[min(asked.count, texts.count) - 1]
                }
            }.checkedAnswer(LibrarianRequest(message: "Tired", shelf: shelf))
        }
        let (playing, other) = (#"{"say": "This one.", "number": 1}"#, #"{"say": "That one.", "number": 2}"#)
        #expect(try await answer([playing, other]) == LibrarianAnswer(say: "That one.", book: .shelf("piranesi")))
        #expect(asked.withLock { $0.map { $0.contains("with Dune, Frank Herbert, which the app cannot offer") } } == [false, true])
        // Twice wrong: what it said stays, without a book.
        #expect(try await answer([playing]).book == nil)
        #expect(asked.withLock { $0.count } == 2)
        #expect(try await answer([other]).book == .shelf("piranesi"))
        #expect(asked.withLock { $0.count } == 1)
    }

    @Test("With the last one finished, or none in the player, it looks for one to start now", arguments: ["dune", nil])
    func nothingPlaying(inPlayer: String?) async throws {
        var shelf = shelf
        shelf.books[1].progress = .finished
        shelf.currentID = inPlayer
        shelf.upNext = ["Piranesi"]
        let request = LibrarianRequest(message: "Tired", shelf: shelf)
        let (_, question) = try await answer(#"{"say": "Here."}"#, to: request)
        #expect(question.instructions.contains("something to start RIGHT AWAY"))
        #expect(question.instructions.contains("They have finished Dune, Frank Herbert") == (inPlayer != nil))
        #expect(question.instructions.contains("Waiting in their “Up Next”: Piranesi."))
        #expect(!question.instructions.contains("They are listening to"))
        #expect(DeviceLibrarian.prompt(request, shortlist: shelf.books, language: "French").contains(request.situation))
    }

    @Test("Its book is one of the listener's by number or by name, or one they do not have")
    func books() async throws {
        let request = LibrarianRequest(message: "Tired", shelf: shelf)
        #expect(try await answer(#"{"say": "Here.", "number": 2, "title": ""}"#, to: request).0.book == .shelf("piranesi"))
        #expect(try await answer(
            #"{"say": "Here.", "number": 0, "title": "Piranesi", "author": "Susanna Clarke", "hours": 7}"#, to: request
        ).0.book == .shelf("piranesi"))
        let (new, _) = try await answer("""
            ```json
            {"say": "Here.", "number": 0, "title": "All Systems Red", "author": "Martha Wells", "hours": 3.5,
             "why": "It is short.", "replies": ["Longer", "Longer", "Funnier"], "remember": "Short books"}
            ```
            """, to: request)
        #expect(new.book == .elsewhere(title: "All Systems Red", author: "Martha Wells", duration: 12_600))
        #expect(new.why == "It is short.")
        #expect(new.replies == ["Longer", "Funnier"])
        #expect(new.taste == "Short books")
        // Never the one playing.
        #expect(try await answer(#"{"say": "Here.", "number": 1}"#, to: request).0.book == nil)
    }

    @Test("A collection of their server is offered whole, once, and never one with nothing left to hear")
    func collections() async throws {
        var shelf = shelf
        shelf.collections = [
            ShelfCollection(id: "heard", name: "Heard", books: ["dune"], bookCount: 1),
            ShelfCollection(id: "tides", name: "Tides", books: ["piranesi", "dune"], bookCount: 2)
        ]
        let text = #"{"say": "Here.", "number": 0, "collection": 1, "title": "", "why": "It is long."}"#
        let (offer, question) = try await answer(text, to: LibrarianRequest(message: "A series", shelf: shelf))
        #expect(offer.book == .collection("tides"))
        #expect(offer.why == "It is long.")
        // Its books by their numbers in the list above it.
        #expect(question.instructions.contains("1. Tides | 2, 1"))
        #expect(!question.instructions.contains("Heard"))

        let request = LibrarianRequest(message: "Another", shelf: shelf, offered: ["tides"])
        #expect(try await answer(text, to: request).0.book == nil)
        #expect(try LibrarianAnswer(say: "Here.", book: .collection("tides")).checked(for: request).book == nil)
    }

    @Test("After a hard word it is told to be gentle, and neither to push a book nor why")
    func gentle() async throws {
        let request = LibrarianRequest(
            message: "Something calm", earlier: [.init(listener: "Hi", librarian: "How are you?")], shelf: shelf, isGentle: true
        )
        let (answer, question) = try await answer(#"{"say": "Of course.", "remember": "Feels low"}"#, to: request)
        #expect(question.instructions.contains("Be gentle with them, and do not push a book"))
        #expect(!question.instructions.contains("now offer a book"))
        #expect(answer.taste == nil)
    }

    @Test("Plain words are still an answer; a failure says why")
    func otherwise() async throws {
        let request = LibrarianRequest(message: "Tired", shelf: shelf)
        #expect(try await answer("Tell me more.", to: request).0 == LibrarianAnswer(say: "Tell me more."))
        await #expect(throws: LibrarianFailure.limitReached) {
            try await ChatGPTLibrarian(language: "French") { _ in throw ChatGPTFailure.limitReached }.answer(request)
        }
        await #expect(throws: LibrarianFailure.withdrawn) {
            try await ChatGPTLibrarian(language: "French") { _ in throw ChatGPTFailure.withdrawn }.answer(request)
        }
        await #expect(throws: RecapFailure.signedOut) {
            try await ChatGPTRecapMind(language: "French") { _, _ in throw ChatGPTFailure.signedOut }
                .recap(of: ["A note."], in: RecapBook(title: "Dune"), goesOn: false) { _ in }
        }
    }

    @Test("The stream is read to its end, and a failure in it is heard")
    func stream() throws {
        var reader = ChatGPTAPI.Reader()
        #expect(try !reader.read(#"data: {"type": "response.output_text.delta", "delta": "Hi"}"#))
        // Cut before its end.
        #expect(throws: ChatGPTFailure.offline) { try reader.reply() }
        #expect(try reader.read(#"data: {"type": "response.completed", "response": {"id": "1"}}"#))
        #expect(try reader.reply() == .init(text: "Hi"))

        var failing = ChatGPTAPI.Reader()
        #expect(throws: ChatGPTFailure.limitReached) {
            _ = try failing.read(
                #"data: {"type": "response.failed", "response": {"error": {"code": "subscription_sharing_usage_limit_exceeded"}}}"#
            )
        }
        #expect(throws: ChatGPTFailure.refused) {
            _ = try failing.read(
                #"data: {"type": "response.incomplete", "response": {"incomplete_details": {"reason": "content_filter"}}}"#
            )
        }
    }

    @Test("The pages a search found, opened and cited come with the answer, each once")
    func pages() throws {
        var reader = ChatGPTAPI.Reader()
        for line in [
            #"{"type": "response.output_item.done", "item": {"type": "web_search_call", "action": {"type": "search", "queries": ["x"], "sources": [{"type": "url", "url": "https://example.com/1"}, {"type": "oai-weather"}]}}}"#,
            #"{"type": "response.output_item.done", "item": {"type": "web_search_call", "action": {"type": "open_page", "url": "https://example.com/2"}}}"#,
            #"{"type": "response.output_text.delta", "delta": "Hi"}"#,
            #"{"type": "response.output_text.annotation.added", "annotation": {"type": "url_citation", "url": "https://example.com/1"}}"#,
            #"{"type": "response.output_item.done", "item": {"type": "message", "content": []}}"#,
            #"{"type": "response.completed"}"#
        ] { _ = try reader.read("data: \(line)") }
        #expect(try reader.reply().text == "Hi")
        #expect(try reader.reply().pages.map(\.absoluteString) == ["https://example.com/1", "https://example.com/2"])
    }

    @Test("An ID token made for another sign-in is refused")
    func identity() {
        func token(_ claims: String) -> String { "e30.\(Data(claims.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")).c2ln" }
        let now = Date(timeIntervalSince1970: 1_000)
        func answers(_ claims: String) -> Bool { ChatGPTAuth.answers(token(claims), clientID: "me", nonce: "n", now: now) }
        #expect(answers(#"{"iss": "https://auth.openai.com", "sub": "s", "aud": "me", "exp": 2000, "nonce": "n"}"#))
        #expect(!answers(#"{"iss": "https://auth.openai.com", "sub": "s", "aud": "me", "exp": 900, "nonce": "n"}"#))
        #expect(!answers(#"{"iss": "https://auth.openai.com", "sub": "s", "aud": ["other"], "exp": 2000, "nonce": "n"}"#))
        #expect(!answers(#"{"iss": "https://auth.openai.com", "sub": "s", "aud": "me", "exp": 2000, "nonce": "x"}"#))
        #expect(!answers(#"{"iss": "https://example.com", "sub": "s", "aud": "me", "exp": 2000, "nonce": "n"}"#))
        #expect(!ChatGPTAuth.answers("nonsense", clientID: "me", nonce: "n"))
    }
}
