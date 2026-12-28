import Foundation
import LibraryModels

/// What a summary is best made of: the chapters it tells, word for word. A summary of their notes would be a summary
/// of summaries.
struct RecapSource: Sendable {
    /// The notes on the chapters before those, to understand them.
    let before: [String]
    /// The chapters to tell, each with its note.
    let chapters: [(number: Int, text: String)]
    /// Their words, by number. A chapter without any is told by its note.
    let texts: [Int: String]

    /// What is put to whoever writes.
    func told(of book: RecapBook) -> String {
        let past = before.isEmpty ? "" : "These notes tell what came before. They are only there for you to understand what "
            + "follows, so do not tell it:\n\n\(before.joined(separator: "\n"))\n\n"
        let story = chapters.map { chapter in
            texts[chapter.number].map { "## \(book.unit.word.capitalized) \(chapter.number)\n\($0)" }
                ?? "## \(book.unit.word.capitalized) \(chapter.number), of which there is only a note\n\(chapter.text)"
        }
        return "\(past)These are \(book.unit.word)s of \(book.line), in order, word for word as a machine heard them: names may be "
            + "misspelled.\n\n\(story.joined(separator: "\n\n"))\n\n"
    }
}

extension ChapterNotes {
    /// What `told` is best told from, by who has `room` for it. Nil when nobody has, or when no word of it was kept.
    func source(of told: [(number: Int, text: String)], in audiobook: AudiobookModel, room: Int) async -> RecapSource? {
        guard room > 0, let first = told.first?.number else { return nil }
        let id = audiobook.id
        let heard = Self.heard(in: audiobook)
        let numbers = Set(told.map(\.number))
        let fixes = fixes(for: id)
        let texts = await Self.texts(
            of: heard.filter { numbers.contains($0.number) }, from: HeardWords(of: id, in: files), room: room,
            fixes: fixes, names: names(for: id)
        )
        guard !texts.isEmpty else { return nil }
        let before = RecapPlan.written(heard.prefix { $0.number < first }, in: notes(for: id)).map { fixes.applied(to: $0.text) }
        return RecapSource(before: before, chapters: told, texts: texts)
    }

    /// The last ones first, as many as there is room for.
    @concurrent
    private static func texts(
        of chapters: [RecapChapter], from words: HeardWords, room: Int, fixes: [NameFix], names: StoryNames
    ) async -> [Int: String] {
        guard let language = words.language else { return [:] }
        let kept = words.kept()
        var texts: [Int: String] = [:]
        var left = room
        for chapter in chapters.reversed() {
            guard let said = words.words(in: chapter.range, language: language, among: kept), !said.isEmpty else { continue }
            let text = said.text
            left -= text.count
            guard left >= 0 else { break }
            texts[chapter.number] = (fixes + names.misheard(in: TranscriptSentence.group(said).map(\.text))).applied(to: text)
        }
        return texts
    }

    /// Writes from `source`, and from the notes when there is none or when its text will not do: refused, too long, or
    /// too much to ask for now. `orNotes` is told why.
    func write(
        from source: RecapSource?, _ whole: (RecapSource) async throws -> String,
        orNotes: (RecapFailure?) async throws -> String
    ) async throws -> String {
        guard let source else { return try await orNotes(nil) }
        do {
            return try await whole(source)
        } catch let failure as RecapFailure where [.unwritable, .later].contains(failure) {
            try Task.checkCancellation()
            Log.transcription.error("The text of the chapters would not do: their notes will")
            return try await orNotes(failure)
        }
    }
}
