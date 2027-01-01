import Foundation
import LibraryModels

/// One part of the story told from its start, as it is kept.
private struct RecapPart: Codable {
    var title: String?
    var sentences: [String]
    var chapters: [Int]
    /// What it was made of: with other notes, it is another part.
    let notes: [String]
    /// The chapters it was written from the text of, by number.
    var read: [Int]?
    let language: String
}

// MARK: - The story from its start
//
// In parts of a few chapters. A part that is full is written once and kept: only the last one is written again as
// the listener gets on. It ends like the short recap, where they stopped.
extension ChapterNotes {
    /// What there is of the one being written. Gone back since, the listener would hear what comes next.
    func draft(_ length: RecapLength, of audiobook: AudiobookModel) -> Recap? {
        let drafts = switch length {
        case .lately: latelyDrafts
        case .brief: drafts
        case .full: storyDrafts
        }
        return drafts[audiobook.id].flatMap {
            $0.isAhead(of: audiobook.latestPosition) || !Self.isNumbered($0, as: audiobook) ? nil : $0
        }
    }

    /// What there is to tell now, whole or not.
    func told(_ length: RecapLength, of audiobook: AudiobookModel) -> Recap? {
        let whole = switch length {
        case .lately: lately
        case .brief: ready
        case .full: stories
        }
        return draft(length, of: audiobook) ?? whole[audiobook.id].flatMap {
            $0.isCurrent(at: audiobook.latestPosition) && Self.isNumbered($0, as: audiobook) ? $0 : nil
        }
    }

    func tell(_ length: RecapLength, of audiobook: AudiobookModel) async throws -> Recap {
        switch length {
        case .lately: try await lately(of: audiobook)
        case .brief: try await recap(of: audiobook)
        case .full: try await story(of: audiobook)
        }
    }

    func story(of audiobook: AudiobookModel) async throws -> Recap {
        let id = audiobook.id
        // One at a time for each audiobook, whoever asks.
        let task = telling[id] ?? Task {
            defer { (telling[id], storyDrafts[id]) = (nil, nil) }
            while true {
                let story = try await writeStory(of: audiobook)
                // A download brought chapters while it was written: its end has their numbers, the rest those of parts.
                guard Self.isNumbered(story, as: audiobook) else { continue }
                stories[id] = story
                return story
            }
        }
        telling[id] = task
        let story = try await task.value
        try Task.checkCancellation()
        return story
    }

    private func writeStory(of audiobook: AudiobookModel) async throws -> Recap {
        let id = audiobook.id
        let (book, position) = (RecapBook(of: audiobook), audiobook.latestPosition)
        let groups = RecapPlan.parts(Self.heard(in: audiobook), of: Self.chapters(of: audiobook).count, in: notes(for: id))
        let known = kept(.story, of: id, as: [RecapPart].self) ?? []
        var parts: [RecapPart] = []
        for group in groups {
            try Task.checkCancellation()
            let texts = group.map(\.text)
            let source = await source(of: group, in: audiobook, room: mind()?.textRoom ?? 0)
            var old = known.first { $0.notes == texts && $0.language == Self.language }
            // By the numbers of now: a download may have brought chapters since.
            if let sentences = old?.sentences { old?.chapters = RecapText.chapters(of: sentences, in: group) }
            // Written from fewer of its chapters, it is written again.
            if let old, source?.texts.keys.allSatisfy((old.read ?? []).contains) ?? true {
                parts.append(old)
            } else {
                do {
                    parts.append(try await writePart(on: group, from: source, of: book, after: parts, in: id, at: position))
                } catch let failure as RecapFailure {
                    guard let old else { throw failure }
                    parts.append(old)
                }
                guard isInLibrary(id) else { throw CancellationError() }
                // Those after it are still to come. One that has grown since is of no more use.
                keep(parts + known.filter { old in
                    old.language == Self.language && !parts.contains { $0.notes.starts(with: old.notes) }
                }, as: .story, of: id)
            }
            storyDrafts[id] = recap(of: parts, in: id, by: book.unit, at: position)
        }
        var story = recap(of: parts, in: id, by: book.unit, at: position)
        // The chapter under way, as the short one tells it.
        if let end = try? await recap(of: audiobook).sentences(from: (groups.last?.last?.number ?? 0) + 1), let first = end.first {
            story.headings[story.sentences.count] = book.unit.whereYouAre(first.chapter)
            story.sentences += end.map(\.text)
            story.chapters += end.map(\.chapter)
        }
        guard !story.sentences.isEmpty else { throw RecapFailure.unwritable }
        try Task.checkCancellation()
        guard isInLibrary(id) else { throw CancellationError() }
        return story
    }

    private func writePart(
        on notes: [(number: Int, text: String)], from source: RecapSource?, of book: RecapBook, after parts: [RecapPart],
        in id: UUID, at position: TimeInterval
    ) async throws -> RecapPart {
        guard let mind = mind() else { throw RecapFailure.unavailable }
        let fixes = fixes(for: id)
        var part = RecapPart(
            sentences: [], chapters: [], notes: notes.map(\.text), read: source?.texts.keys.sorted(), language: Self.language
        )
        func read(_ text: String, isWhole: Bool) {
            let (title, text) = RecapText.titled(text, isWhole: isWhole)
            part.title = title
            part.sentences = RecapText.spoken(text, after: part.sentences, isWhole: isWhole)
            part.chapters = RecapText.chapters(of: part.sentences, in: notes)
        }
        let soFar: RecapMind.SoFar = { [weak self] text in
            guard let self, !Task.isCancelled else { return }
            let count = part.sentences.count
            read(text, isWhole: false)
            if part.sentences.count > count { storyDrafts[id] = recap(of: parts + [part], in: id, by: book.unit, at: position) }
        }
        let text = try await write(from: source) { source in
            try await mind.answer(mind.part(of: source, in: book), soFar: soFar)
        } orNotes: { failure in
            // The text is tried again next time.
            if failure == .later { part.read = nil }
            return try await mind.answer(mind.part(of: notes.map { fixes.applied(to: $0.text) }, in: book), soFar: soFar)
        }
        read(text, isWhole: true)
        guard !part.sentences.isEmpty else { throw RecapFailure.unwritable }
        return part
    }

    private func recap(of parts: [RecapPart], in id: UUID, by unit: RecapUnit, at position: TimeInterval) -> Recap {
        var recap = Recap(
            sentences: [], position: position, language: Self.language, writer: mind()?.writer.rawValue, unit: unit
        )
        for part in parts {
            recap.headings[recap.sentences.count] = part.title ?? Self.name(of: part.chapters, by: unit)
            recap.sentences += part.sentences
            recap.chapters += part.chapters
        }
        return recap.fixed(by: fixes(for: id))
    }

    private static func name(of chapters: [Int], by unit: RecapUnit) -> String {
        guard let first = chapters.first, let last = chapters.last, first != last else { return unit.name(chapters.first ?? 1) }
        return unit.names(first, to: last)
    }
}
