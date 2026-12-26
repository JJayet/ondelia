import Foundation

/// A chapter as the recap knows it: where it is, and what to call it.
struct RecapChapter: Equatable, Sendable, Identifiable {
    /// Its place among the audiobook's chapters, from 1.
    let number: Int
    let title: String
    let range: Range<TimeInterval>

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
    /// Settings key: how many days away before a recap is offered, 0 for never. Synced.
    static let daysKey = "recap.afterDays"
    static let daysChoices = [3, 7, 0]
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
        let start = max(chapter.range.lowerBound, position - longestStretch)
        return RecapChapter(number: chapter.number, title: chapter.title, range: start..<position)
    }

    /// The note on `chapter`. Two devices may each have written one: the last with words in it.
    static func note(on chapter: RecapChapter, in notes: [ChapterNote]) -> ChapterNote? {
        let candidates = notes.filter { $0.covers(chapter) }
        return candidates.filter { !$0.isFailed }.max { $0.writtenAt < $1.writtenAt } ?? candidates.first
    }

    /// The heard chapters nobody wrote a note on. One that failed is tried again only by another writer.
    static func unwritten(_ heard: [RecapChapter], in notes: [ChapterNote], writer: String, version: Int) -> [RecapChapter] {
        heard.filter { chapter in
            guard let note = note(on: chapter, in: notes) else { return true }
            return note.isFailed && (note.writer, note.version) != (writer, version)
        }
    }

    /// The notes a recap is made of, oldest first: those of the last chapters heard.
    static func told(_ heard: [RecapChapter], in notes: [ChapterNote]) -> [ChapterNote] {
        heard.suffix(chaptersTold).compactMap { note(on: $0, in: notes) }.filter { !$0.isFailed }
    }

    /// About how long writing notes on `chapters` takes, in minutes: two for an hour of audio.
    static func minutes(for chapters: [RecapChapter]) -> Int {
        let hours = chapters.reduce(0) { $0 + $1.duration } / 3600
        return max(1, Int((hours * 2).rounded(.up)))
    }
}

/// "Previously…": the sentences read before the audiobook goes on.
struct Recap: Codable, Equatable, Sendable {
    var sentences: [String]
    /// Where the listener was when it was written. It says nothing of what follows.
    var position: TimeInterval
    /// What it is written in, for the voice.
    var language: String
    /// `ChapterNoteModel.Writer`: the page says who wrote it.
    var writer: String?

    /// How long a voice takes to say it.
    var duration: TimeInterval { sentences.reduce(0) { $0 + Self.seconds(toSay: $1) } }

    /// What is left from the start of the sentence at `index`.
    func timeLeft(from index: Int) -> TimeInterval {
        sentences.dropFirst(index).reduce(0) { $0 + Self.seconds(toSay: $1) }
    }

    static func seconds(toSay sentence: String) -> TimeInterval { Double(sentence.count) / 15 + 0.4 }

    /// Whether it still ends where the listener is. Playing a little, or stepping back on resuming, changes
    /// nothing to it.
    func isCurrent(at position: TimeInterval) -> Bool { abs(self.position - position) < 90 }

    /// Whether it tells what comes after `position`, stepping back on resuming aside.
    func isAhead(of position: TimeInterval) -> Bool { self.position - position >= 90 }
}
