import Foundation
import FoundationModels

extension Recommender {
    /// A fresh session each turn, the conversation replayed in the prompt: it stays inside the
    /// model's context however long the listener talks.
    static func modelReply(_ conversation: Conversation, history: [AudiobookModel], shortlist: [Candidate]) async throws -> GeneratedPicks {
        let language = Locale.current.localizedString(forLanguageCode: Locale.current.language.languageCode?.identifier ?? "en") ?? "English"
        let session = LanguageModelSession(instructions: """
            \(conversation.persona.voice)

            You suggest audiobooks to a listener, as a change from what they usually play. Only \
            pick from the numbered candidates. Each reason is one short sentence, in your voice, \
            that names one book from their history and what the two share: a genre or a theme from \
            the blurbs. When the listener asks for something, pick what fits it best and answer \
            them in the intro. Never claim a link you cannot see in the lists. Write in \(language).
            """)
        return try await session.respond(
            to: prompt(history: history, shortlist: shortlist, conversation: conversation),
            generating: GeneratedPicks.self
        ).content
    }

    static func prompt(history: [AudiobookModel], shortlist: [Candidate], conversation: Conversation? = nil) -> String {
        let played = history.map { book in
            let state = book.isFinished
                ? "finished"
                : "\(Int(book.currentPosition / max(book.duration, 1) * 100))% listened"
            return "- \(book.title ?? "") by \(book.author ?? "unknown") (\(state))"
        }
        let options = shortlist.enumerated().map { index, candidate in
            var line = "\(index + 1). \(candidate.title) by \(candidate.author ?? "unknown")"
            if let duration = candidate.duration { line += " (\(Int((duration / 3600).rounded()))h)" }
            if !candidate.genres.isEmpty { line += " [\(candidate.genres.prefix(3).joined(separator: ", "))]" }
            // Servers often keep the blurb as HTML.
            let blurb = candidate.blurb
                .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .prefix(120)
            if !blurb.isEmpty { line += ": \(blurb)" }
            return line
        }
        var sections = [
            "Books the listener played, most recent first:\n" + played.joined(separator: "\n"),
            "Candidates:\n" + options.joined(separator: "\n"),
        ]
        guard let conversation else { return sections.joined(separator: "\n\n") }
        if !conversation.already.isEmpty {
            sections.append("The app already suggests, and you may mention:\n" + conversation.already.map { pick in
                "- \(pick.candidate.title): \(pick.reason)"
            }.joined(separator: "\n"))
        }
        // The last few turns, cut short: the context holds about 4k tokens.
        let earlier = conversation.earlier.suffix(3).map { exchange in
            "Listener: \(exchange.request.prefix(200))\nYou: \(exchange.reply.prefix(200))"
        }
        if !earlier.isEmpty { sections.append("So far:\n" + earlier.joined(separator: "\n")) }
        if let request = conversation.request { sections.append("The listener now asks: \(request.prefix(200))") }
        return sections.joined(separator: "\n\n")
    }
}

/// Picks first, so the intro is written knowing them.
@Generable
struct GeneratedPicks {
    @Guide(description: "The three best candidates for this listener, best first", .count(3))
    var picks: [GeneratedPick]
    @Guide(description: "One or two sentences in your voice, to the listener: what you make of their listening, or your answer to what they asked")
    var intro: String
}

@Generable
struct GeneratedPick {
    @Guide(description: "The candidate's number in the list")
    var number: Int
    @Guide(description: "One short sentence in your voice naming a book the listener played and what the two share")
    var reason: String
}
