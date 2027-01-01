import Foundation
@testable import Isora
import LibraryModels
import Testing

@Suite("The Librarian: the conversation")
@MainActor
struct LibrarianConversationTests {
    /// Says what it is told to, or nothing until it is cancelled.
    private struct Script: LibrarianMind {
        var answer: @Sendable (LibrarianRequest) throws -> LibrarianAnswer
        var hangs = false

        func answer(_ request: LibrarianRequest) async throws -> LibrarianAnswer {
            if hangs { try await Task.sleep(for: .seconds(60)) }
            return try answer(request)
        }
    }

    private let tastes: LibrarianTastes
    private let folder = URL.temporaryDirectory.appending(path: "librarian-\(UUID().uuidString)")
    private let history: LibrarianHistory
    private let shelf = LibrarianShelf(books: [
        ShelfBook(id: "emma", title: "Emma", author: "Jane Austen"), ShelfBook(id: "piranesi", title: "Piranesi")
    ])

    init() throws {
        tastes = LibrarianTastes(defaults: try #require(UserDefaults(suiteName: "librarian-\(UUID().uuidString)")))
        history = LibrarianHistory(folder: folder)
    }

    private func conversation(
        hangs: Bool = false, look: @escaping @MainActor (WantedBook) async -> WantedBook? = { _ in nil },
        announce: @escaping @MainActor (String) -> Void = { _ in },
        _ answer: @escaping @Sendable (LibrarianRequest) throws -> LibrarianAnswer
    ) -> LibrarianConversation {
        LibrarianConversation(
            tastes: tastes, wanted: WantedBooks(store: .inMemory()), shelf: { [shelf] in shelf },
            mind: { Script(answer: answer, hangs: hangs) }, look: look, history: history, announce: announce
        )
    }

    private func settled(_ conversation: LibrarianConversation) async throws {
        for _ in 0..<200 where conversation.isThinking { try await Task.sleep(for: .milliseconds(10)) }
        try #require(!conversation.isThinking)
    }

    @Test("An answer brings its audiobook, its replies and what it noted; the next one knows about them")
    func answers() async throws {
        let conversation = conversation { request in
            request.earlier.isEmpty
                ? LibrarianAnswer(say: "Here.", book: .shelf("emma"), why: "Light.", replies: ["Shorter"], taste: "No fantasy")
                : LibrarianAnswer(say: "Offered \(request.offered.sorted()), \(request.tastes), \(request.earlier.map(\.listener))")
        }
        conversation.send("  Tired ")
        try await settled(conversation)
        #expect(conversation.turns.map(\.message) == ["Tired"])
        #expect(conversation.offers.map(\.offer.title) == ["Emma"])
        #expect(conversation.replies == ["Shorter"])
        #expect(tastes.notes == ["No fantasy"])

        conversation.send("Shorter")
        try await settled(conversation)
        #expect(conversation.turns.last?.reply?.say == #"Offered ["emma"], ["No fantasy"], ["Tired"]"#)
        #expect(conversation.replies.isEmpty)
    }

    @Test("Stopped, the message goes back to the field and nothing is kept of the turn")
    func stops() async throws {
        let conversation = conversation(hangs: true) { _ in LibrarianAnswer(say: "Too late.") }
        conversation.send("Tired")
        #expect(conversation.isThinking)
        conversation.stop()
        #expect(conversation.turns.isEmpty)
        #expect(conversation.draft == "Tired")
    }

    @Test("A failure says why, and can be tried again")
    func retries() async throws {
        let conversation = conversation { _ in throw LibrarianFailure.refused }
        conversation.send("Tired")
        try await settled(conversation)
        guard case .failed(let failure)? = conversation.turns.last?.state else {
            Issue.record("It should have failed")
            return
        }
        #expect(failure == .refused)
        conversation.retry()
        #expect(conversation.isThinking)
        try await settled(conversation)
        #expect(conversation.turns.count == 1)
    }

    @Test("In distress, the answer is the app’s, at once, and no model is asked")
    func distress() {
        let conversation = conversation { _ in
            Issue.record("No model should have been asked")
            return LibrarianAnswer(say: "")
        }
        conversation.send("I want to die")
        #expect(!conversation.isThinking)
        #expect(conversation.turns.last?.reply?.say == Distress.answer())
        #expect(conversation.offers.isEmpty)
    }

    @Test("The number to call is the one the answer gives, and there is none where it gives none")
    func helpline() {
        #expect(Distress.helpline(region: .france)?.absoluteString == "tel:3114")
        #expect(Distress.givesNumber(Distress.answer(region: .france)))
        for region in [Locale.Region.belgium, .unitedStates, nil] {
            #expect(Distress.helpline(region: region) == nil)
            #expect(!Distress.givesNumber(Distress.answer(region: region)))
        }
    }

    @Test("An answer is read out loud, and so is the lack of one, with the reason")
    func announcements() async throws {
        var heard: [String] = []
        let conversation = conversation(announce: { heard.append($0) }) { request in
            guard request.message == "Tired" else { throw LibrarianFailure.refused }
            return LibrarianAnswer(say: "Here.", book: .shelf("emma"), why: "Light.")
        }
        conversation.send("Tired")
        try await settled(conversation)
        conversation.send("Sad")
        try await settled(conversation)
        #expect(heard == ["Here. Emma", LibrarianConversation.noAnswer + " " + LibrarianFailure.refused.message])
    }

    @Test("What was said in distress is shown to no model afterwards, which is only told to be gentle")
    func distressStaysHere() async throws {
        let conversation = conversation { request in
            LibrarianAnswer(say: "\(request.isGentle), \(request.earlier.map(\.listener))", taste: "Feels low")
        }
        conversation.send("Hello")
        try await settled(conversation)
        conversation.send("I want to die")
        conversation.send("Something calm")
        try await settled(conversation)
        #expect(conversation.turns.last?.reply?.say == #"true, ["Hello"]"#)
        #expect(tastes.notes == ["Feels low"])
        #expect(conversation.turns.last?.reply?.taste == nil)
        // A new conversation knows nothing of it.
        conversation.startOver()
        conversation.send("Hello")
        try await settled(conversation)
        #expect(conversation.turns.last?.reply?.say == "false, []")
    }

    @Test("Taken back from ChatGPT while it was asked, the answer comes from this device")
    func withdrawn() async throws {
        var minds: [any LibrarianMind] = [
            Script(answer: { _ in throw LibrarianFailure.withdrawn }), Script(answer: { _ in LibrarianAnswer(say: "From here.") })
        ]
        let conversation = LibrarianConversation(
            tastes: tastes, wanted: WantedBooks(store: .inMemory()), shelf: { [shelf] in shelf }, mind: { minds.removeFirst() },
            history: history
        )
        conversation.send("Tired")
        try await settled(conversation)
        #expect(conversation.turns.map(\.message) == ["Tired"])
        #expect(conversation.turns.last?.reply?.say == "From here.")
    }

    @Test("A book the listener does not have is ready for Want to Read, with the reason")
    func elsewhere() async throws {
        let conversation = conversation { _ in
            LibrarianAnswer(say: "Try this.", book: .elsewhere(title: "All Systems Red", author: "Martha Wells", duration: 11_700), why: "Dry.")
        }
        conversation.send("Funny")
        try await settled(conversation)
        guard case .elsewhere(let book)? = conversation.offers.last?.offer.book else {
            Issue.record("It should be a book from elsewhere")
            return
        }
        #expect(book.reason == "Dry.")
        #expect(book.source == .librarian)
    }

    @Test("Its cover follows, without touching the rest of the answer")
    func cover() async throws {
        let conversation = conversation(look: { book in
            var book = book
            book.hardcoverID = 7
            return book
        }) { _ in
            LibrarianAnswer(say: "Try this.", book: .elsewhere(title: "All Systems Red", author: nil, duration: 0), why: "Dry.", taste: "Short books")
        }
        conversation.send("Funny")
        func found() -> Int? {
            if case .elsewhere(let book)? = conversation.offers.last?.offer.book { book.hardcoverID } else { nil }
        }
        for _ in 0..<200 where found() == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(found() == 7)
        #expect(conversation.offers.last?.offer.why == "Dry.")
        #expect(conversation.turns.last?.reply?.taste == "Short books")
    }

    @Test("A conversation is kept as it goes, opens again as it was after a restart, and carries on as the same one")
    func kept() async throws {
        let answer: @Sendable (LibrarianRequest) throws -> LibrarianAnswer = { request in
            switch request.earlier.count {
            case 0: LibrarianAnswer(say: "Here.", book: .shelf("emma"), why: "Light.", taste: "No fantasy")
            case 1: LibrarianAnswer(say: "Or this.", book: .elsewhere(title: "All Systems Red", author: "Martha Wells", duration: 11_700), why: "Dry.")
            default: LibrarianAnswer(say: "\(request.offered.sorted()), \(request.offeredElsewhere.map(\.line))")
            }
        }
        let first = conversation(answer)
        for message in ["Tired", "Another"] {
            first.send(message)
            try await settled(first)
        }
        let id = first.id
        first.startOver()
        #expect(first.turns.isEmpty)
        #expect(first.id != id)

        let kept = try #require(LibrarianHistory(folder: folder).conversations.first)
        #expect(history.conversations.count == 1)
        let later = conversation(answer)
        later.open(kept)
        #expect(later.turns.map(\.message) == ["Tired", "Another"])
        #expect(later.offers.map(\.offer.title) == ["Emma", "All Systems Red"])
        #expect(later.offers.map(\.offer.why) == ["Light.", "Dry."])
        #expect(later.turns.first?.reply?.taste == "No fantasy")
        later.send("Again")
        try await settled(later)
        #expect(later.turns.last?.reply?.say == #"["emma"], ["All Systems Red, Martha Wells"]"#)
        #expect(history.conversations.map(\.id) == [id])
        #expect(history.conversations.first?.turns.count == 3)

        history.delete(id)
        #expect(LibrarianHistory(folder: folder).conversations.isEmpty)
    }

    @Test("A collection offered whole is kept as one")
    func keptCollection() throws {
        let collection = ShelfCollection(id: "tides", name: "Tides", author: "Susanna Clarke", bookCount: 2, duration: 7_200)
        let kept = LibrarianHistory.Offer(.init(book: .collection(collection), why: "It is long."))
        let read = try JSONDecoder().decode(LibrarianHistory.Offer.self, from: JSONEncoder().encode(kept)).offer
        guard case .collection(let found) = read.book else { Issue.record("No longer a collection"); return }
        #expect(found == collection)
        #expect(read.why == "It is long.")
    }

    @Test("A conversation without an answer is not kept, nor one in which the listener was in distress")
    func notKept() async throws {
        let failing = conversation { _ in throw LibrarianFailure.refused }
        failing.send("Tired")
        try await settled(failing)
        #expect(history.conversations.isEmpty)

        let conversation = conversation { _ in LibrarianAnswer(say: "Hello.") }
        conversation.send("Hello")
        try await settled(conversation)
        #expect(history.conversations.count == 1)
        conversation.send("I want to die")
        #expect(history.conversations.isEmpty)
        conversation.send("Something calm")
        try await settled(conversation)
        #expect(history.conversations.isEmpty)
        #expect(LibrarianHistory(folder: folder).conversations.isEmpty)
    }

    @Test("Past the limit, the oldest conversation goes")
    func limit() {
        for number in 0...LibrarianHistory.limit {
            history.keep([.init(message: "\(number)", state: .answered(.init(say: "")))], as: UUID())
        }
        #expect(history.conversations.count == LibrarianHistory.limit)
        #expect(history.conversations.first?.turns.first?.message == "\(LibrarianHistory.limit)")
        #expect(history.conversations.last?.turns.first?.message == "1")
    }

    @Test("The prompt numbers the audiobooks and says how far each got")
    func prompt() {
        let request = LibrarianRequest(
            message: "Tired", shelf: LibrarianShelf(books: [
                ShelfBook(id: "1", title: "Dune", author: "Frank Herbert", progress: .underway(0.25), isListened: true)
            ]), tastes: ["No fantasy"]
        )
        let text = DeviceLibrarian.prompt(
            request, shortlist: [ShelfBook(id: "2", title: "Emma", author: "Jane Austen", duration: 36_000, genres: ["Classics"])],
            language: "French"
        )
        #expect(text.contains("Dune by Frank Herbert (25% heard)"))
        #expect(text.contains("1. Emma by Jane Austen (10h) [Classics]"))
        #expect(text.contains("Their tastes: No fantasy"))
        #expect(text.contains("Listener: Tired"))
        #expect(text.hasSuffix("Answer in French."))
    }
}
