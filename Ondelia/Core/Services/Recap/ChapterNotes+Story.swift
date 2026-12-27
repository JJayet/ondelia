import Foundation
import LibraryModels

/// One part of the story told from its start, as it is kept.
private struct RecapPart: Codable {
    var title: String?
    var sentences: [String]
    var chapters: [Int]
    /// What it was made of: with other notes, it is another part.
    let notes: [String]
    let language: String
}

// MARK: - The story from its start
//
// In parts of a few chapters. A part that is full is written once and kept: only the last one is written again as
// the listener gets on. It ends like the short recap, where they stopped.
extension ChapterNotes {
    /// What there is of the one being written. Gone back since, the listener would hear what comes next.
    func draft(_ length: RecapLength, of audiobook: AudiobookModel) -> Recap? {
        (length == .brief ? drafts : storyDrafts)[audiobook.id].flatMap {
            $0.isAhead(of: audiobook.latestPosition) ? nil : $0
        }
    }

    /// What there is to tell now, whole or not.
    func told(_ length: RecapLength, of audiobook: AudiobookModel) -> Recap? {
        draft(length, of: audiobook) ?? (length == .brief ? ready : stories)[audiobook.id].flatMap {
            $0.isCurrent(at: audiobook.latestPosition) ? $0 : nil
        }
    }

    func tell(_ length: RecapLength, of audiobook: AudiobookModel) async throws -> Recap {
        length == .brief ? try await recap(of: audiobook) : try await story(of: audiobook)
    }

    func story(of audiobook: AudiobookModel) async throws -> Recap {
        let id = audiobook.id
        // One at a time for each audiobook, whoever asks.
        let task = telling[id] ?? Task {
            defer { (telling[id], storyDrafts[id]) = (nil, nil) }
            let story = try await writeStory(of: audiobook)
            stories[id] = story
            return story
        }
        telling[id] = task
        let story = try await task.value
        try Task.checkCancellation()
        return story
    }

    private func writeStory(of audiobook: AudiobookModel) async throws -> Recap {
        let id = audiobook.id
        let (book, position) = (RecapBook(of: audiobook), audiobook.latestPosition)
        let groups = RecapPlan.parts(Self.heard(in: audiobook), of: audiobook.sortedChapters.count, in: notes(for: id))
        let known = kept(.story, of: id, as: [RecapPart].self) ?? []
        var parts: [RecapPart] = []
        for group in groups {
            try Task.checkCancellation()
            let texts = group.map(\.text)
            if let part = known.first(where: { $0.notes == texts && $0.language == Self.language }) {
                parts.append(part)
            } else {
                parts.append(try await writePart(on: group, of: book, after: parts, in: id, at: position))
                guard isInLibrary(id) else { throw CancellationError() }
                // Those after it are still to come. One that has grown since is of no more use.
                keep(parts + known.filter { old in
                    old.language == Self.language && !parts.contains { $0.notes.starts(with: old.notes) }
                }, as: .story, of: id)
            }
            storyDrafts[id] = recap(of: parts, in: id, at: position)
        }
        var story = recap(of: parts, in: id, at: position)
        // The chapter under way, as the short one tells it.
        if let end = try? await recap(of: audiobook).sentences(from: (groups.last?.last?.number ?? 0) + 1), let first = end.first {
            story.headings[story.sentences.count] = String(
                format: NSLocalizedString("Chapter %d, where you are", comment: "The story so far: over its last sentences"),
                first.chapter
            )
            story.sentences += end.map(\.text)
            story.chapters += end.map(\.chapter)
        }
        guard !story.sentences.isEmpty else { throw RecapFailure.unwritable }
        try Task.checkCancellation()
        guard isInLibrary(id) else { throw CancellationError() }
        return story
    }

    private func writePart(
        on notes: [(number: Int, text: String)], of book: RecapBook, after parts: [RecapPart], in id: UUID,
        at position: TimeInterval
    ) async throws -> RecapPart {
        guard let mind = mind() else { throw RecapFailure.unavailable }
        let fixes = fixes(for: id)
        var part = RecapPart(sentences: [], chapters: [], notes: notes.map(\.text), language: Self.language)
        func read(_ text: String, isWhole: Bool) {
            let (title, text) = RecapText.titled(text, isWhole: isWhole)
            part.title = title
            part.sentences = RecapText.spoken(text, after: part.sentences, isWhole: isWhole)
            part.chapters = RecapText.chapters(of: part.sentences, in: notes)
        }
        let request = mind.part(of: notes.map { fixes.applied(to: $0.text) }, in: book)
        let text = try await mind.answer(request) { [weak self] text in
            guard let self, !Task.isCancelled else { return }
            let count = part.sentences.count
            read(text, isWhole: false)
            if part.sentences.count > count { storyDrafts[id] = recap(of: parts + [part], in: id, at: position) }
        }
        read(text, isWhole: true)
        guard !part.sentences.isEmpty else { throw RecapFailure.unwritable }
        return part
    }

    private func recap(of parts: [RecapPart], in id: UUID, at position: TimeInterval) -> Recap {
        var recap = Recap(sentences: [], position: position, language: Self.language, writer: mind()?.writer.rawValue)
        for part in parts {
            recap.headings[recap.sentences.count] = part.title ?? Self.name(of: part.chapters)
            recap.sentences += part.sentences
            recap.chapters += part.chapters
        }
        return recap.fixed(by: fixes(for: id))
    }

    private static func name(of chapters: [Int]) -> String {
        guard let first = chapters.first, let last = chapters.last, first != last else {
            return String(format: NSLocalizedString("Chapter %d", comment: "Chapter number"), chapters.first ?? 1)
        }
        return String(
            format: NSLocalizedString("Chapters %1$d to %2$d", comment: "The story so far: over a part without a title"), first, last
        )
    }
}
