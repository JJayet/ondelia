import Foundation

/// A chapter as the recap knows it: where it is, and what to call it.
struct RecapChapter: Equatable, Sendable, Identifiable {
    /// Its place among the audiobook's chapters, from 1.
    let number: Int
    let title: String
    let range: Range<TimeInterval>
    var unit = RecapUnit.chapter

    var id: TimeInterval { range.lowerBound }
    var duration: TimeInterval { range.upperBound - range.lowerBound }
}

/// What was kept of one chapter: see `ChapterNoteModel`.
struct ChapterNote: Equatable, Sendable {
    let range: Range<TimeInterval>
    /// Empty when it could not be written.
    var text: String
    var writer = ""
    var version = 0
    var writtenAt = Date.distantPast

    var isFailed: Bool { text.isEmpty }

    func covers(_ chapter: RecapChapter) -> Bool {
        abs(range.lowerBound - chapter.range.lowerBound) < 2 && abs(range.upperBound - chapter.range.upperBound) < 2
    }
}

/// What a recap is about, and when to offer one. Pure: nothing here reads audio or asks a model.
enum RecapPlan {
    /// Settings key: how many days away before a recap is offered, 0 when there are no summaries at all. Synced.
    static let daysKey = "recap.afterDays"
    static let daysChoices = [3, 7]
    static let defaultDays = 7
    /// Settings key: a play from headphones, a car or the lock screen starts with the recap. Synced.
    static let startsAloneKey = "recap.startsAlone"

    static var days: Int { UserDefaults.standard.object(forKey: daysKey) as? Int ?? defaultDays }
    static var startsAlone: Bool { UserDefaults.standard.bool(forKey: startsAloneKey) }

    /// A shorter one is a part's title or a dedication: nothing happens in it.
    static let shortestChapter: TimeInterval = 90
    /// How many chapters back a recap goes.
    static let chaptersTold = 6
    /// Less than this into a chapter says nothing yet.
    static let shortestStretch: TimeInterval = 3 * 60
    /// The most of a chapter under way that is heard again to end the recap where the listener stopped.
    static let longestStretch: TimeInterval = 20 * 60

    /// Chapters longer than this on average are the files of an audiobook, or the whole of it.
    static let longestChapter: TimeInterval = 90 * 60
    /// What an audiobook is cut into then: whole blocks of what is heard.
    static let part: TimeInterval = 6 * HeardWords.block

    /// Whether the chapters of an audiobook say nothing of its story, for lack of any or for being too long.
    static func isCut(_ count: Int, lasting duration: TimeInterval) -> Bool {
        count == 0 || duration / Double(count) > longestChapter
    }

    /// An audiobook of `duration` without chapters, in parts of half an hour. A short end goes with the part before it.
    static func parts(of duration: TimeInterval) -> [RecapChapter] {
        let count = max(1, Int(((duration - part / 3) / part).rounded(.up)))
        return (0..<count).map { index in
            let start = Double(index) * part
            let end = index == count - 1 ? duration : start + part
            return RecapChapter(
                number: index + 1, title: "\(start.clockFormatted) – \(end.clockFormatted)", range: start..<max(start, end), unit: .part
            )
        }
    }

    /// Whether the listener was away long enough.
    static func isDue(lastPlayed: Date, days: Int, now: Date = Date()) -> Bool {
        days > 0 && lastPlayed > .distantPast && now.timeIntervalSince(lastPlayed) >= Double(days) * 24 * 3600
    }

    /// The chapters behind `position`, in order: all a recap may ever speak of.
    static func heard(_ chapters: [RecapChapter], upTo position: TimeInterval) -> [RecapChapter] {
        chapters.filter {
            // A few seconds of silence are often left when the next chapter is announced.
            $0.range.upperBound <= position + 5 && $0.duration >= shortestChapter && !isCredits($0)
        }
    }

    /// Titled like credits and as short as they are: "The End" can be a chapter.
    private static func isCredits(_ chapter: RecapChapter) -> Bool {
        chapter.duration <= CreditsCandidates.hintedChapter && CreditsCandidates.hintsAtCredits(chapter.title)
    }

    /// The part of the chapter under way that was heard, its end when it is long. Nil when it is too
    /// little to tell.
    static func stretch(of chapters: [RecapChapter], upTo position: TimeInterval) -> RecapChapter? {
        guard let chapter = chapters.first(where: { $0.range.contains(position) }),
              !isCredits(chapter),
              position - chapter.range.lowerBound >= shortestStretch else { return nil }
        // On a block of the chapter, so what was written down of it as it played serves.
        let skipped = max(0, position - longestStretch - chapter.range.lowerBound)
        let start = chapter.range.lowerBound + (skipped / HeardWords.block).rounded(.up) * HeardWords.block
        return RecapChapter(number: chapter.number, title: chapter.title, range: start..<position, unit: chapter.unit)
    }

    /// The note on `chapter`. Two devices may each have written one: the last with words in it.
    static func note(on chapter: RecapChapter, in notes: [ChapterNote]) -> ChapterNote? {
        let candidates = notes.filter { $0.covers(chapter) }
        return candidates.filter { !$0.isFailed }.max { $0.writtenAt < $1.writtenAt } ?? candidates.first
    }

    /// The heard chapters nobody wrote a note on. One that failed is tried again only by a writer that has not tried,
    /// or that got better since. Two devices with different writers each try once.
    static func unwritten(_ heard: [RecapChapter], in notes: [ChapterNote], writer: String, version: Int) -> [RecapChapter] {
        heard.filter { chapter in
            let tries = notes.filter { $0.covers(chapter) }
            return tries.allSatisfy(\.isFailed) && !tries.contains { $0.writer == writer && $0.version >= version }
        }
    }

    /// The notes a recap is made of, oldest first: those of the last chapters heard.
    static func told(_ heard: [RecapChapter], in notes: [ChapterNote]) -> [(number: Int, text: String)] {
        written(heard.suffix(chaptersTold), in: notes)
    }

    /// The words of the notes on `chapters`, each with the number of its chapter.
    static func written(_ chapters: some Sequence<RecapChapter>, in notes: [ChapterNote]) -> [(number: Int, text: String)] {
        chapters.compactMap { chapter in
            note(on: chapter, in: notes).flatMap { $0.isFailed ? nil : (chapter.number, $0.text) }
        }
    }

    /// The chapters with a note, in the parts a story told from its start has. A part that is full never changes: it is
    /// written once. `total` is how many chapters the audiobook has.
    static func parts(_ heard: [RecapChapter], of total: Int, in notes: [ChapterNote]) -> [[(number: Int, text: String)]] {
        let size = max(5, Int((Double(total) / 6).rounded(.up)))
        return stride(from: 0, to: heard.count, by: size).map { start in
            written(heard[start..<min(start + size, heard.count)], in: notes)
        }.filter { !$0.isEmpty }
    }

    /// About how long writing notes on `chapters` takes, in minutes: two for an hour of audio.
    static func minutes(for chapters: [RecapChapter]) -> Int {
        let hours = chapters.reduce(0) { $0 + $1.duration } / 3600
        return max(1, Int((hours * 2).rounded(.up)))
    }
}
