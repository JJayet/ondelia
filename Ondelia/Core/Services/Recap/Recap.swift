import Foundation

/// How much of the story is told.
enum RecapLength: Sendable {
    /// The last five minutes. See `ChapterNotes+Lately`.
    case lately
    /// The last chapters, in half a minute.
    case brief
    /// From the start, a part at a time.
    case full
}

/// "Previously…": the sentences read before the audiobook goes on.
struct Recap: Codable, Equatable, Sendable {
    var sentences: [String]
    /// The chapter each comes from, by its number.
    var chapters: [Int] = []
    /// The titles of its parts, each at the place of the sentence it is over.
    var headings: [Int: String] = [:]
    /// Where the listener was when it was written. It says nothing of what follows.
    var position: TimeInterval
    /// What it is written in, for the voice.
    var language: String
    /// `ChapterNoteModel.Writer`: the page says who wrote it.
    var writer: String?
    /// What `chapters` counts. Nil in those kept before there were parts.
    var unit: RecapUnit?

    static func usualDuration(_ length: RecapLength) -> TimeInterval {
        switch length {
        case .lately: 20
        case .brief: 35
        case .full: 80
        }
    }

    /// How long a voice takes to say it.
    var duration: TimeInterval { sentences.reduce(0) { $0 + Self.seconds(toSay: $1) } }

    /// What is left from the start of the sentence at `index`.
    func timeLeft(from index: Int) -> TimeInterval {
        sentences.dropFirst(index).reduce(0) { $0 + Self.seconds(toSay: $1) }
    }

    static func seconds(toSay sentence: String) -> TimeInterval { Double(sentence.count) / 15 + 0.4 }

    /// The most it can be ahead of the listener: resuming steps back half a minute at most.
    private static let stepBack: TimeInterval = 35

    /// Whether it still ends where the listener is. Playing a little, or stepping back on resuming, changes
    /// nothing to it.
    func isCurrent(at position: TimeInterval, within seconds: TimeInterval = 90) -> Bool {
        position - self.position < seconds && !isAhead(of: position)
    }

    /// Whether it tells what comes after `position`, stepping back on resuming aside.
    func isAhead(of position: TimeInterval) -> Bool { self.position - position >= Self.stepBack }

    /// With the names the listener put right.
    func fixed(by fixes: [NameFix]) -> Recap {
        var recap = self
        recap.sentences = sentences.map { fixes.applied(to: $0) }
        recap.headings = headings.mapValues { fixes.applied(to: $0) }
        return recap
    }

    /// The sentences told from chapter `number` on.
    func sentences(from number: Int) -> [(text: String, chapter: Int)] {
        Array(zip(sentences, chapters).drop { $1 < number }).map { ($0, $1) }
    }
}
