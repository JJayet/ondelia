import Foundation
import LibraryModels

// MARK: - "I lost track"
//
// The last five minutes, for whoever heard them without listening. Made of what was said in them, not of notes: there
// may be none yet. Kept while the app runs, and no longer: it is of use for a minute.
extension ChapterNotes {
    static let lapse: TimeInterval = 5 * 60
    /// Less than this into an audiobook says nothing yet.
    static let soonest: TimeInterval = 60

    func canTellLately(of audiobook: AudiobookModel) -> Bool {
        canWrite && !audiobook.isFinished && audiobook.latestPosition >= Self.soonest && audio(audiobook) != nil
    }

    func lately(of audiobook: AudiobookModel) async throws -> Recap {
        let id = audiobook.id
        while true {
            let position = audiobook.latestPosition
            // A minute more is another minute lost.
            if let told = lately[id], told.isCurrent(at: position, within: 20) { return told }
            let underWay = catchingUp[id]
            let task = underWay ?? Task {
                defer { (catchingUp[id], latelyDrafts[id]) = (nil, nil) }
                // What was told of another moment would pass for this one's.
                lately[id] = nil
                let recap = try await writeLately(audiobook, upTo: position)
                lately[id] = recap
                return recap
            }
            catchingUp[id] = task
            let recap = try await task.value
            try Task.checkCancellation()
            guard isInLibrary(id) else { throw CancellationError() }
            // One asked for earlier may say too little by now, and one from before going back, too much.
            if !recap.isAhead(of: audiobook.latestPosition), underWay == nil { return recap }
        }
    }

    private func writeLately(_ audiobook: AudiobookModel, upTo position: TimeInterval) async throws -> Recap {
        guard let mind = mind() else { throw RecapFailure.unavailable }
        guard let audio = audio(audiobook) else { throw RecapFailure.unheard }
        let id = audiobook.id
        let text = try await said(since: max(0, position - Self.lapse), upTo: position, in: audiobook, by: openEar(audio, false))
        // Music, or a language that is not the audiobook's.
        guard text.split(whereSeparator: \.isWhitespace).count >= 40 else { throw RecapFailure.unwritable }
        var recap = Recap(sentences: [], position: position, language: Self.language, writer: mind.writer.rawValue)
        let fixes = fixes(for: id)
        // Who the people are, as of then: the listener may have gone on. The one with little room would tell it again.
        let heard = mind.textRoom > 0 ? RecapPlan.heard(Self.chapters(of: audiobook), upTo: position) : []
        let before = RecapPlan.told(heard, in: notes(for: id)).suffix(2).map(\.text)
        let request = mind.lately(text, after: before.map { fixes.applied(to: $0) }, in: RecapBook(of: audiobook))
        let written = try await mind.answer(request) { [weak self] text in
            guard let self, !Task.isCancelled else { return }
            let sentences = RecapText.spoken(text, after: recap.sentences, isWhole: false)
            guard sentences != recap.sentences else { return }
            recap.sentences = sentences
            latelyDrafts[id] = recap
        }
        recap.sentences = RecapText.spoken(written, after: recap.sentences)
        guard !recap.sentences.isEmpty else { throw RecapFailure.unwritable }
        try Task.checkCancellation()
        return recap
    }

    /// The words between two moments, with the names right. Heard by whole blocks of each chapter: those played are kept.
    private func said(
        since start: TimeInterval, upTo position: TimeInterval, in audiobook: AudiobookModel, by hear: Ear
    ) async throws -> String {
        let id = audiobook.id
        let words = HeardWords(of: id, in: files)
        var texts: [String] = []
        for chapter in Self.chapters(of: audiobook) where chapter.range.upperBound > start && chapter.range.lowerBound < position {
            let end = min(chapter.range.upperBound, position)
            let from = max(chapter.range.lowerBound, start)
            let skipped = ((from - chapter.range.lowerBound) / HeardWords.block).rounded(.down) * HeardWords.block
            let heard = try await hear(chapter.range.lowerBound + skipped..<end)
            let kept = words.language.flatMap { words.words(in: from..<end, language: $0) }
            texts.append(kept.map(\.text) ?? heard)
        }
        let text = texts.joined(separator: " ")
        return fixes(for: id, heardIn: [text]).applied(to: text)
    }
}
