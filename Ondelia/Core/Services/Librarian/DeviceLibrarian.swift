import Foundation
import FoundationModels
import Synchronization

/// Apple's model, on this device. It knows little about books by itself, so it only ever picks a number in
/// a list of the listener's own, and nothing leaves the device.
struct DeviceLibrarian: LibrarianMind {
    /// What the Librarian speaks: the language of the screen around it, named in English for the model.
    let language: String

    init(language: String = Self.displayLanguage) { self.language = language }

    static var displayLanguage: String {
        let code = Bundle.main.preferredLocalizations.first
            .map { Locale(identifier: $0).language.languageCode?.identifier ?? $0 } ?? "en"
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    private static let known = Mutex<(failure: LibrarianFailure?, at: Date)?>(nil)

    /// Why it cannot answer here; nil when it can. As of a few seconds ago: screens ask each time they are
    /// drawn, and iOS takes longer than an image to say.
    static var unavailability: LibrarianFailure? {
        guard let last = known.withLock({ $0 }) else { return askUnavailability() }
        if last.at.timeIntervalSinceNow < -5 {
            // One at a time.
            known.withLock { $0?.at = .now }
            Task.detached(priority: .utility) { askUnavailability() }
        }
        return last.failure
    }

    @discardableResult
    private static func askUnavailability() -> LibrarianFailure? {
        let failure: LibrarianFailure? = switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.deviceNotEligible): .deviceUnsupported
        case .unavailable(.appleIntelligenceNotEnabled): .deviceOff
        case .unavailable: .deviceNotReady
        }
        known.withLock { $0 = (failure, .now) }
        return failure
    }

    func answer(_ request: LibrarianRequest) async throws -> LibrarianAnswer {
        if let failure = Self.unavailability { throw failure }
        do {
            let keywords = try await keywords(for: request)
            var shortlist = request.shelf.shortlist(matching: keywords, offered: request.offered)
            do {
                return try await reply(to: request, from: shortlist)
            } catch where DeviceModelFailure(error) == .tooLong {
                shortlist = Array(shortlist.prefix(shortlist.count / 2))
                return try await reply(to: request, from: shortlist)
            }
        } catch {
            guard let failure = DeviceModelFailure(error) else { throw error }
            Log.ui.error("The on-device model failed: \(error.localizedDescription)")
            switch failure {
            case .refused: throw LibrarianFailure.refused
            case .unavailable: throw LibrarianFailure.deviceNotReady
            default: throw LibrarianFailure.unreadable
            }
        }
    }

    /// The words that find on the shelf what the listener is after. None when the shelf fits whole.
    private func keywords(for request: LibrarianRequest) async throws -> [String] {
        guard request.shelf.eligible(offered: request.offered).count > LibrarianShelf.shortlistSize else { return [] }
        let session = LanguageModelSession(instructions: """
            You turn what a listener says about their mood or their wishes into words that find a fitting \
            audiobook among genres and blurbs. Tired means light and short; bored means gripping.
            """)
        return try await session.respond(to: Self.conversation(request), generating: GeneratedSearch.self).content.keywords
    }

    private func reply(to request: LibrarianRequest, from shortlist: [ShelfBook]) async throws -> LibrarianAnswer {
        let session = LanguageModelSession(instructions: instructions(for: request))
        let reply = try await session.respond(
            to: Self.prompt(request, shortlist: shortlist, language: language), generating: GeneratedAnswer.self
        ).content
        try Task.checkCancellation()
        var answer = LibrarianAnswer(say: reply.say, why: reply.why, replies: reply.replies, taste: reply.taste)
        // Someone who is not well is not sold a book, nor remembered for it.
        if reply.intent == .comfort { answer.taste = nil }
        if reply.intent == .offerBook, shortlist.indices.contains(reply.number - 1) {
            answer.book = .shelf(shortlist[reply.number - 1].id)
        }
        return answer
    }

    // MARK: - What it is told

    private func instructions(for request: LibrarianRequest) -> String {
        """
        You are the Librarian of an audiobook app: a good neighbourhood bookseller, warm, direct, curious, with a \
        little humour. You speak with a listener to find their next audiobook. Short, simple sentences. No emoji, no \
        flattery, no lists, no Markdown.
        First react to what they just said, and really adapt to it: someone tired does not want what someone bored wants.
        \(Self.pace(of: request))
        Offer one book, by its number in the list, and nothing outside the list: it is all you know. If nothing fits, say \
        so and offer the closest. Say nothing about a book that the list does not say, and never spoil a plot.
        If they seem really unwell, offer no book: say that it matters, and invite them to talk to someone close.
        Write every word in \(language), though these instructions are in English. Where \(language) has a formal "you" \
        (vous in French, Sie in German), always use it.
        """
    }

    private static func pace(of request: LibrarianRequest) -> String {
        if request.isGentle { return "Be gentle with them, and do not push a book: offer one only if they ask for it." }
        return request.hasJustAsked
            ? "You asked them something last time: now offer a book."
            : "Offer a book as soon as you know a mood or a wish. If it is really too vague, ask one short question."
    }

    static func prompt(_ request: LibrarianRequest, shortlist: [ShelfBook], language: String) -> String {
        var sections = [request.situation]
        let history = request.shelf.history.prefix(8)
        if !history.isEmpty {
            sections.append("What they listened to, the last one first:\n" + history.map(line).joined(separator: "\n"))
        }
        if !request.tastes.isEmpty { sections.append("Their tastes: " + request.tastes.joined(separator: "; ")) }
        sections.append(shortlist.isEmpty
            ? "There is no audiobook left to offer: say so."
            : "The books you can offer:\n" + shortlist.enumerated().map { index, book in
                "\(index + 1). \(line(book))\(blurb(of: book))"
            }.joined(separator: "\n"))
        sections.append(conversation(request))
        if let refusal = request.refusal { sections.append(refusal) }
        sections.append("Answer in \(language).")
        return sections.joined(separator: "\n\n")
    }

    /// The last turns and the new message, cut short to fit.
    static func conversation(_ request: LibrarianRequest) -> String {
        let earlier = request.earlier.suffix(3).map { exchange in
            "Listener: \(exchange.listener.prefix(200))\nYou: \(exchange.librarian.prefix(200))"
                + (exchange.book.map { " (you offered \($0))" } ?? "")
        }
        return (earlier + ["Listener: \(request.message.prefix(400))"]).joined(separator: "\n")
    }

    private static func line(_ book: ShelfBook) -> String {
        var line = book.title
        if let author = book.author { line += " by \(author)" }
        var facts: [String] = []
        if book.duration > 0 { facts.append("\(max(1, Int((book.duration / 3600).rounded())))h") }
        switch book.progress {
        case .notStarted: break
        case .underway(let share): facts.append("\(Int(share * 100))% heard")
        case .finished: facts.append("finished")
        }
        if !facts.isEmpty { line += " (\(facts.joined(separator: ", ")))" }
        if !book.genres.isEmpty { line += " [\(book.genres.prefix(3).joined(separator: ", "))]" }
        return line
    }

    private static func blurb(of book: ShelfBook) -> String {
        book.blurb.isEmpty ? "" : ": \(book.blurb.prefix(110))"
    }
}

@Generable
struct GeneratedSearch {
    @Guide(
        description: "Six to ten single words or short phrases, in English and in the listener's language, such as cozy, funny, humour, space",
        .maximumCount(10)
    )
    var keywords: [String]
}

@Generable
enum GeneratedIntent {
    case offerBook, askQuestion, answerQuestion, comfort
}

/// In the order it is written: the book first, so what is said is said knowing it.
@Generable
struct GeneratedAnswer {
    @Guide(description: "What to do now. comfort is only for someone who seems really unwell")
    var intent: GeneratedIntent
    @Guide(description: "The number of the book offered, or 0 for none", .range(0...LibrarianShelf.shortlistSize))
    var number: Int
    @Guide(description: "When a book is offered, one sentence of at most 20 words linking it to what they just said. Otherwise empty")
    var why: String
    @Guide(description: "What you tell them, at most 28 words, reacting to what they said, without the book's title")
    var say: String
    @Guide(description: "Three things they could answer you, of at most 4 words each, precise and different", .count(3))
    var replies: [String]
    @Guide(description: "A lasting taste in books they just stated, at most 7 words. Never their mood, health or private life. Almost always empty")
    var taste: String
}
