import Foundation

/// What an audiobook is told in: its chapters, or the parts Ondelia cuts one without chapters into.
enum RecapUnit: String, Codable, Sendable {
    case chapter, part

    /// For whoever writes.
    var word: String { self == .chapter ? "chapter" : "part" }

    func name(_ number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Chapter %d", comment: "Chapter number")
            : NSLocalizedString("Part %d", comment: "A part of an audiobook without chapters, by its number"), number)
    }

    /// Over a part of the story without a title.
    func names(_ first: Int, to last: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Chapters %1$d to %2$d", comment: "The story so far: over a part without a title")
            : NSLocalizedString("Parts %1$d to %2$d", comment: "The story so far: over some parts of an audiobook without chapters"), first, last)
    }

    /// Over the last sentences of the story.
    func whereYouAre(_ number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Chapter %d, where you are", comment: "The story so far: over its last sentences")
            : NSLocalizedString("Part %d, where you are", comment: "The story so far: over its last sentences"), number)
    }

    /// While the notes are written.
    func progress(_ number: Int, of total: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Chapter %d of %d", comment: "Writing the notes on the chapters heard")
            : NSLocalizedString("Part %1$d of %2$d", comment: "Writing the notes on the parts heard"), number, total)
    }

    /// The same, in the Live Activity.
    func activity(_ number: Int, of total: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Summary: chapter %1$d of %2$d", comment: "Live Activity: the notes on the chapters heard")
            : NSLocalizedString("Summary: part %1$d of %2$d", comment: "Live Activity: the notes on the parts heard"), number, total)
    }

    func toSumUp(_ count: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("%d chapters to sum up", comment: "The story so far: chapters without notes yet")
            : NSLocalizedString("%d parts to sum up", comment: "The story so far: parts without notes yet"), count)
    }

    func alreadyHeard(_ count: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("%d chapters already heard", comment: "Chapters without notes yet")
            : NSLocalizedString("%d parts already heard", comment: "Parts without notes yet"), count)
    }

    /// The tab with a note on each.
    var all: String {
        self == .chapter
            ? NSLocalizedString("Chapters", comment: "Chapters button")
            : NSLocalizedString("Parts", comment: "The story so far: tab, for an audiobook without chapters")
    }

    func backTo(_ number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Back to chapter %d", comment: "The story so far: show the notes on all the chapters")
            : NSLocalizedString("Back to part %d", comment: "The story so far: show the notes on all the parts"), number)
    }

    func listenAgain(_ number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Listen to chapter %d again", comment: "The story so far: button beside a note")
            : NSLocalizedString("Listen to part %d again", comment: "The story so far: button beside a note"), number)
    }

    func lastScene(_ number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("Last scene, chapter %d", comment: "The story so far: listen again to where a character was last")
            : NSLocalizedString("Last scene, part %d", comment: "The story so far: listen again to where a character was last"), number)
    }

    func see(_ number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("See chapter %d", comment: "The story so far: under an answer")
            : NSLocalizedString("See part %d", comment: "The story so far: under an answer"), number)
    }

    /// Of a sentence of the recap.
    func origin(_ number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("This sentence comes from chapter %d, see its notes", comment: "The story so far")
            : NSLocalizedString("This sentence comes from part %d, see its notes", comment: "The story so far"), number)
    }

    /// Over the questions.
    func promise(_ last: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("I stop at chapter %d, like you.", comment: "The story so far: over the questions")
            : NSLocalizedString("I stop at part %d, like you.", comment: "The story so far: over the questions"), last)
    }

    func whatHappened(in number: Int) -> String {
        String(format: self == .chapter
            ? NSLocalizedString("What happened in chapter %d?", comment: "The story so far: a question to tap")
            : NSLocalizedString("What happened in part %d?", comment: "The story so far: a question to tap"), number)
    }
}
