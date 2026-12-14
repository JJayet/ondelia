import Foundation
import FoundationModels

extension Recommender {
    /// Design 16c, after a book: its series' next volume, a book in the same spirit by someone
    /// else, and a breather of an evening or two. Any of them can be missing.
    static func directions(
        books: [AudiobookModel],
        collections: [CollectionModel],
        server: [AudiobookShelfAPI.Item],
        persona: Persona,
        rejected: Set<String> = []
    ) -> [Pick] {
        var picks: [Pick] = []
        if let next = nextInSeries(books: books, collections: collections), !rejected.contains(next.id) {
            let tag = NSLocalizedString("Next", comment: "Recommendations, after a book: its series' next volume")
            picks.append(Pick(kind: .nextInSeries, candidate: next.candidate, tag: tag, reason: next.reason))
        }
        let history = Array(history(books).prefix(historySize))
        var taken = rejected.union(picks.map(\.id))
        // The breather is chosen first, being the narrower pick, and shown last.
        let short = shortlist(for: .shorter, books: books, collections: collections, server: server, excluding: taken, atLeast: 1)
        let breather = short.first { ($0.duration ?? .infinity) <= Mood.shortLimit }
        if let breather { taken.insert(breather.id) }
        if let same = differentShortlist(books: books, collections: collections, server: server, excluding: taken, atLeast: 1).first {
            let tag = NSLocalizedString("Same Spirit", comment: "Recommendations, after a book: a book alike, by someone else")
            picks.append(Pick(kind: .different, candidate: same, tag: tag, reason: statedReason(same, history: history, persona: persona)))
        }
        if let breather {
            picks.append(Pick(
                kind: .different,
                candidate: breather,
                tag: NSLocalizedString("A Breather", comment: "Recommendations, after a book: a short one"),
                reason: NSLocalizedString("An evening or two, before diving back in.", comment: "Recommendations, after a book: why a short one")
            ))
        }
        return picks
    }

    /// The persona's line over the directions; nil without the model, or when it fails.
    static func finishLine(for book: AudiobookModel, directions: [Pick], persona: Persona) async -> String? {
        guard isModelAvailable, !directions.isEmpty else { return nil }
        let session = LanguageModelSession(instructions: """
            \(persona.voice)

            The listener just finished an audiobook. In one sentence of at most 25 words, tell \
            them briefly what you make of it and invite them to choose among the directions \
            given. \(languageRule)
            """)
        let prompt = "Finished: \(book.title ?? "") by \(book.author ?? "unknown").\nDirections:\n"
            + directions.map { "- \($0.tag): \($0.candidate.title)" }.joined(separator: "\n")
            + "\n\nAnswer in \(language)."
        let line = try? await session.respond(to: prompt).content.trimmingCharacters(in: .whitespacesAndNewlines)
        return line?.isEmpty == false ? line : nil
    }
}
