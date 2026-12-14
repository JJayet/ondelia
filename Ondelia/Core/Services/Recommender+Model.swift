import Foundation
import FoundationModels

extension Recommender {
    /// The listener's language, named in English for the model.
    static var language: String {
        // The app's display language, so the Librarian speaks the language of the screen around it.
        let code = Bundle.main.preferredLocalizations.first.map { Locale(identifier: $0).language.languageCode?.identifier ?? $0 } ?? "en"
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    /// The model drifts back to English, and to the familiar "you", unless told plainly.
    static var languageRule: String {
        "Write every word in \(language), even though these instructions are in English. Where \(language) has a formal "
            + "\"you\" (vous in French, Sie in German), always use it. No Markdown."
    }

    /// A fresh session each turn, the conversation replayed in the prompt: it stays inside the
    /// model's context however long the listener talks.
    static func modelReply(_ conversation: Conversation, history: [AudiobookModel], shortlist: [Candidate]) async throws -> GeneratedPicks {
        let session = LanguageModelSession(instructions: """
            \(Librarian.voice)

            You suggest audiobooks to a listener, as a change from what they usually play. Only \
            pick from the numbered candidates. Each reason is one short sentence, in your voice, \
            that names one book from their history and what the two share: a genre or a theme from \
            the blurbs. When the listener asks for something, pick what fits it best and answer \
            them in the intro. Never claim a link you cannot see in the lists. Say something new each \
            turn: never repeat a sentence from what you said before. \(languageRule)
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
        sections.append("Answer in \(language).")
        return sections.joined(separator: "\n\n")
    }
}

/// Picks first, so the intro is written knowing them.
@Generable
struct GeneratedPicks {
    @Guide(description: "The three best candidates for this listener, best first", .count(3))
    var picks: [GeneratedPick]
    @Guide(description: "One sentence of at most 25 words, in your voice, to the listener: what you make of their listening, or your answer to what they asked")
    var intro: String
    @Guide(description: "Three short answers the listener could tap to steer your next picks, about mood, tone or theme and never about length", .count(3))
    var replies: [GeneratedReply]
}

@Generable
struct GeneratedReply {
    @Guide(description: "Two or three words the listener would say, such as Cozier, Funnier, More hopeful")
    var label: String
    @Guide(description: "Five to eight single words or short phrases that find such books in genres and blurbs, in English and in the listener's language, such as cozy, cosy, wholesome, slice of life, feel-good")
    var keywords: [String]
}

@Generable
struct GeneratedPick {
    @Guide(description: "The candidate's number in the list")
    var number: Int
    @Guide(description: "Two to four words over the title, saying what kind of pick it is, in your voice")
    var tag: String
    @Guide(description: "One short sentence in your voice naming a book the listener played and what the two share")
    var reason: String
}
