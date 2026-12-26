import Foundation

/// The Librarian through the listener's ChatGPT: it knows books beyond theirs. What leaves is what the
/// listener said yes to: the messages, the books they have and how far they are, and the tastes noted.
struct ChatGPTLibrarian: LibrarianMind {
    typealias Ask = @Sendable (ChatGPTAPI.Question) async throws -> String

    let language: String
    let ask: Ask

    init(
        language: String = DeviceLibrarian.displayLanguage,
        ask: @escaping Ask = { try await ChatGPTAccount.shared.answer($0, for: .librarian) }
    ) {
        self.language = language
        self.ask = ask
    }

    /// How much of the conversation goes along, and how many books: a large library would take a large share
    /// of the plan with every message.
    static let turnLimit = 14
    static let bookLimit = 400

    func answer(_ request: LibrarianRequest) async throws -> LibrarianAnswer {
        let books = Self.books(of: request)
        do {
            let text = try await ask(ChatGPTAPI.Question(
                instructions: instructions(for: request, books: books),
                messages: Self.messages(of: request), schema: Self.schema
            ))
            return Self.answer(in: text, books: books)
        } catch let failure as ChatGPTFailure {
            throw LibrarianFailure(failure)
        }
    }

    /// Those that say the most about the listener first, for the few libraries that do not fit.
    static func books(of request: LibrarianRequest) -> [ShelfBook] {
        let history = request.shelf.history
        let heard = Set(history.map(\.id))
        return Array((history + request.shelf.books.filter { !heard.contains($0.id) }).prefix(bookLimit))
    }

    static func messages(of request: LibrarianRequest) -> [ChatGPTAPI.Message] {
        request.earlier.suffix(turnLimit).flatMap { exchange -> [ChatGPTAPI.Message] in
            let offer = exchange.book.map { " [\($0)]" } ?? ""
            return [.init(role: .user, text: exchange.listener), .init(role: .assistant, text: exchange.librarian + offer)]
        } + [.init(role: .user, text: request.message)]
    }

    // MARK: - What it is told

    private func instructions(for request: LibrarianRequest, books: [ShelfBook]) -> String {
        let shelf = request.shelf
        let offered = shelf.books.filter { request.offered.contains($0.id) }.map(\.title) + request.offeredElsewhere.map(\.line)
        return """
            You are the Librarian of Ondelia, an audiobook app. You speak with a listener to find their next audiobook, \
            as a good neighbourhood bookseller would: warm, direct, curious, with a little humour when it fits. Short, \
            simple sentences. No emoji, no flattery, no lists, no Markdown. Write every word in \(language); where it has \
            a formal "you" (vous in French, Sie in German), always use it.

            THE LISTENER
            Now playing: \(shelf.currentID.flatMap { shelf[$0] }.map(Self.name) ?? "nothing").
            Tastes you noted: \(Self.list(request.tastes)).
            Wants to read, and does not have: \(Self.list(request.wanted)). No use offering these again.
            Already offered in this conversation: \(Self.list(offered)).
            Their library (number. title, author | length | how far they are):
            \(books.enumerated().map { Self.line($1, number: $0 + 1) }.joined(separator: "\n"))

            HOW TO ANSWER
            1. First react to what they just said, their mood, their wish, their refusal, and really adapt to it. \
            Someone tired does not want what someone bored wants.
            2. \(Self.pace(of: request))
            3. One book at a time, and never one already offered or turned down. What they finished, took up again or left \
            midway says a lot, and you may say so in passing, without assuming why they stopped. A book of their library \
            goes by its number, even under a translated title or in another edition. Never the one playing nor a \
            finished one.
            4. Take one of their books when it truly fits, otherwise a real book that exists as an audiobook. Never invent \
            a title, an author or a narrator: if you are not sure, take another book or say you do not know.
            5. To a question about a book, answer without giving away anything of its plot, and offer none.
            6. "remember" only holds a lasting taste in books they just stated clearly, in 7 words at most. Never their \
            mood, health, private life or relatives. Almost always empty.
            7. If they seem really unwell, offer nothing: say that it matters, and invite them to talk to someone close. If \
            they speak of dying or of hurting themselves, say this: \(Distress.answer())
            8. To anything else, answer in one sentence and come back to books.

            FORMAT
            Only this JSON, with nothing around it:
            {"say": what you tell them, 28 words at most, without the title of the book, "number": the number of a book of \
            their library, or 0, "title", "author": those of a book they do not have, or empty, "hours": about how long its \
            audiobook lasts, or 0, "why": with a book, one sentence of 20 words at most that ties it to what they just \
            said, otherwise empty, "replies": three things they could answer you, 4 words at most each, precise and \
            different, "remember": ""}
            """
    }

    private static func pace(of request: LibrarianRequest) -> String {
        if request.isGentle { return "Be gentle with them, and do not push a book: offer one only if they ask for it." }
        return "Offer a book as soon as you have a mood or a wish. If it is really too vague, ask one short question. "
            + (request.hasJustAsked ? "You asked one last time: now offer a book." : "Never two questions in a row without a book.")
    }

    private static func name(_ book: ShelfBook) -> String {
        [book.title, book.author].compactMap { $0 }.joined(separator: ", ")
    }

    private static func list(_ items: [String]) -> String { items.isEmpty ? "nothing" : items.joined(separator: "; ") }

    private static func line(_ book: ShelfBook, number: Int) -> String {
        let length = book.duration > 0 ? "\(max(1, Int((book.duration / 3600).rounded())))h" : "?"
        let progress = switch book.progress {
        case .notStarted: "not started"
        case .underway(let share): "\(Int(share * 100))% heard"
        case .finished: "finished"
        }
        return "\(number). \(name(book)) | \(length) | \(progress)"
    }

    // MARK: - What it says

    static let schema = ChatGPTAPI.Schema(name: "librarian_answer", json: """
        {"type": "object", "additionalProperties": false,
         "required": ["say", "number", "title", "author", "hours", "why", "replies", "remember"],
         "properties": {
          "say": {"type": "string"}, "number": {"type": "integer"}, "title": {"type": "string"},
          "author": {"type": "string"}, "hours": {"type": "number"}, "why": {"type": "string"},
          "replies": {"type": "array", "items": {"type": "string"}}, "remember": {"type": "string"}}}
        """)

    private struct Written: Decodable {
        let say: String
        let number: Int?
        let title: String?
        let author: String?
        let hours: Double?
        let why: String?
        let replies: [String]?
        let remember: String?
    }

    /// Text that is not the JSON asked for is what it says, without a book.
    static func answer(in text: String, books: [ShelfBook]) -> LibrarianAnswer {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let written = try? JSONDecoder().decode(Written.self, from: Data(text[start...end].utf8))
        else { return LibrarianAnswer(say: text) }
        var answer = LibrarianAnswer(
            say: written.say, why: written.why ?? "", replies: written.replies ?? [], taste: written.remember
        )
        if let number = written.number, books.indices.contains(number - 1) {
            answer.book = .shelf(books[number - 1].id)
        } else if let title = written.title, !title.isEmpty {
            answer.book = .elsewhere(title: title, author: written.author, duration: max(0, min(written.hours ?? 0, 200)) * 3600)
        }
        return answer
    }
}

extension LibrarianFailure {
    init(_ failure: ChatGPTFailure) {
        self = switch failure {
        case .signedOut: .signedOut
        case .withdrawn: .withdrawn
        case .limitReached: .limitReached
        case .notEligible: .notEligible
        case .busy: .busy
        case .refused: .refused
        case .offline: .offline
        case .unreadable, .unsupported: .unreadable
        }
    }
}
