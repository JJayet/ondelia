import Foundation
import LibraryModels

// MARK: - What was said, for a question about the story
extension ChapterNotes {
    /// The passages behind the listener that `question` is about. `notes` are those on the chapters heard.
    ///
    /// The words of a chapter are kept as it is heard. Those of an audiobook begun before that, or on another device,
    /// are missing: the two chapters the question is most likely about are heard first, for a few seconds.
    func passages(
        about question: String, in audiobook: AudiobookModel, notes: [(number: Int, text: String)], room: Int
    ) async -> [RecapPassage] {
        let id = audiobook.id
        let position = audiobook.latestPosition
        var chapters = Self.heard(in: audiobook)
        if !audiobook.isFinished, let current = Self.chapters(of: audiobook).first(where: { $0.range.contains(position) }),
           position > current.range.lowerBound {
            chapters.append(RecapChapter(
                number: current.number, title: current.title, range: current.range.lowerBound..<position, unit: current.unit
            ))
        }
        let words = HeardWords(of: id, in: files)
        let missing = await Self.missing(in: likely(chapters, for: question, notes: notes), from: words)
        if let audio = audio(audiobook), !missing.isEmpty, !isWriting(about: id) { await hear(missing, in: audio) }
        guard !Task.isCancelled else { return [] }
        return await Self.passages(
            about: question, in: chapters, from: words, notes: notes, room: room, fixes: fixes(for: id), names: names(for: id)
        )
    }

    /// The last ones when no note speaks of it.
    private func likely(_ chapters: [RecapChapter], for question: String, notes: [(number: Int, text: String)]) -> [RecapChapter] {
        let scores = RecapPassage.scores(of: notes.map(\.text), for: RecapText.words(in: question, from: 3))
        let told = Dictionary(zip(notes.map(\.number), scores)) { first, _ in first }
        return Array(chapters.sorted { (told[$0.number, default: 0], $0.number) > (told[$1.number, default: 0], $1.number) }.prefix(2))
    }

    @concurrent
    static func missing(in chapters: [RecapChapter], from words: HeardWords) async -> [RecapChapter] {
        guard let language = words.language else { return chapters }
        let kept = words.kept()
        return chapters.filter { chapter in
            HeardWords.blocks(of: chapter.range).contains { words.words(in: $0, language: language, among: kept) == nil }
        }
    }

    /// Whatever is heard in time is kept: asked again, it goes on from there.
    func hear(_ chapters: [RecapChapter], in audio: RecapAudio) async {
        let hearing = Task {
            let hear = try await openEar(audio, false)
            for chapter in chapters { _ = try await hear(chapter.range) }
        }
        let limit = Task {
            try await Task.sleep(for: .seconds(15))
            hearing.cancel()
        }
        await withTaskCancellationHandler { _ = await hearing.result } onCancel: { hearing.cancel() }
        limit.cancel()
    }

    @concurrent
    private static func passages(
        about question: String, in chapters: [RecapChapter], from words: HeardWords, notes: [(number: Int, text: String)], room: Int,
        fixes: [NameFix], names: StoryNames
    ) async -> [RecapPassage] {
        guard let language = words.language else { return [] }
        let kept = words.kept()
        let passages = chapters.flatMap { chapter in
            RecapPassage.passages(
                in: HeardWords.blocks(of: chapter.range).flatMap { words.words(in: $0, language: language, among: kept) ?? [] },
                of: chapter.number
            )
        }
        // As the notes write them: a question does too.
        let fixes = fixes + names.misheard(in: passages.map(\.text))
        let fixed = passages.map { RecapPassage(chapter: $0.chapter, start: $0.start, text: fixes.applied(to: $0.text)) }
        return RecapPassage.relevant(fixed, to: question, notes: notes, room: room)
    }
}
