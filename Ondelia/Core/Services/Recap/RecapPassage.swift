import Foundation

/// A few sentences of an audiobook as they were heard: what a question about the story is answered from, with the notes.
struct RecapPassage: Equatable, Sendable {
    let chapter: Int
    let start: TimeInterval
    var text: String

    /// Whole sentences, about a minute each.
    static func passages(in words: [TranscriptionSegment], of chapter: Int) -> [RecapPassage] {
        var passages: [RecapPassage] = []
        for sentence in TranscriptSentence.group(words) {
            if let last = passages.last, last.text.count + sentence.text.count < 1_000 {
                passages[passages.count - 1].text += " \(sentence.text)"
            } else {
                passages.append(RecapPassage(chapter: chapter, start: sentence.start, text: sentence.text))
            }
        }
        return passages
    }

    /// Those that speak of `question`, then the last ones, as many as there is `room` for, in order.
    ///
    /// The audiobook may be in another language than the question. The notes are in the listener's: a word found in one
    /// counts for every passage of its chapter.
    static func relevant(
        _ passages: [RecapPassage], to question: String, notes: [(number: Int, text: String)], room: Int
    ) -> [RecapPassage] {
        let asked = RecapText.words(in: question, from: 3)
        let said = scores(of: passages.map(\.text), for: asked)
        let told = Dictionary(zip(notes.map(\.number), scores(of: notes.map(\.text), for: asked))) { first, _ in first }
        let ranked = zip(passages, said).map { (passage: $0, score: $1 + told[$0.chapter, default: 0]) }
            .sorted { ($0.score, $0.passage.start) > ($1.score, $1.passage.start) }
        var left = room
        return ranked.prefix { ranked in
            left -= ranked.passage.text.count + 14
            return left >= 0
        }.map(\.passage).sorted { $0.start < $1.start }
    }

    /// How much each text says of `asked`: a word that is everywhere counts for little.
    static func scores(of texts: [String], for asked: Set<String>) -> [Double] {
        let shared = texts.map { RecapText.words(in: $0, from: 3).intersection(asked) }
        let counts = shared.reduce(into: [String: Int]()) { counts, words in for word in words { counts[word, default: 0] += 1 } }
        return shared.map { words in words.reduce(0) { $0 + log(Double(texts.count + 1) / Double(counts[$1] ?? 1)) } }
    }
}
