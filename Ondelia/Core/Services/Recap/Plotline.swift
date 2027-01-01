import Foundation

/// A question the story raised, and what was told of it since: "Who poisoned the count?"
struct Plotline: Codable, Equatable, Identifiable, Sendable {
    struct Step: Codable, Equatable, Sendable {
        let chapter: Int
        var text: String
        /// It gives the answer.
        var isAnswer = false
        /// The last chapter read when this was written. Gone back before it, the listener does not see it: it may
        /// say more than its own chapter does.
        let readTo: Int
    }

    /// Its place among those of the audiobook, in the order they came up.
    let id: Int
    /// As it was first asked: it never changes, or it would tell what was learnt since.
    var title: String
    var steps: [Step]

    var isSettled: Bool { steps.last?.isAnswer == true }
    var lastChapter: Int { steps.last?.chapter ?? 0 }

    /// What of it is behind a listener who heard as far as `chapter`.
    func upTo(_ chapter: Int) -> Plotline? {
        let told = steps.filter { $0.readTo <= chapter }
        return told.isEmpty ? nil : Plotline(id: id, title: title, steps: told)
    }

    func fixed(by fixes: [NameFix]) -> Plotline {
        var plotline = self
        plotline.title = fixes.applied(to: title)
        for index in steps.indices { plotline.steps[index].text = fixes.applied(to: steps[index].text) }
        return plotline
    }
}

/// The plotlines of one audiobook, and the notes they were found in.
///
/// Read in order, a few chapters at a time, and never written again: whoever writes gets what is open and the notes
/// that follow. So nothing in it knows more than the listener did at that point.
struct PlotLedger: Codable, Equatable, Sendable {
    /// A note, by the number of its chapter.
    typealias Note = (number: Int, text: String)

    private struct Batch: Codable, Equatable {
        let chapters: [Int]
        let notes: [String]
    }

    private var batches: [Batch] = []
    private(set) var plotlines: [Plotline] = []
    let language: String
    /// The last chapter read when the listener last looked. 0 when they never did.
    var seen = 0

    init(language: String) { self.language = language }

    /// How many notes were read.
    var count: Int { batches.reduce(0) { $0 + $1.notes.count } }
    var lastChapter: Int { batches.last?.chapters.last ?? 0 }

    /// Whether it read all of `notes`, and others after them: the listener went back.
    func goesFurther(than notes: [Note]) -> Bool {
        count > notes.count && batches.flatMap(\.notes).starts(with: notes.map(\.text))
    }

    /// As it was before the first note that is not one of `notes`.
    func matching(_ notes: [Note]) -> PlotLedger {
        var ledger = self
        var place = 0
        ledger.batches = Array(batches.prefix { batch in
            let there = notes.dropFirst(place).prefix(batch.notes.count)
            place += batch.notes.count
            return there.map(\.text) == batch.notes && there.map(\.number) == batch.chapters
        })
        ledger.plotlines = plotlines.compactMap { $0.upTo(ledger.lastChapter) }
        return ledger
    }

    // MARK: - What is asked

    /// How many chapters are read at once. More, and what happens in the first ones is lost among the others.
    private static let most = 10
    /// How many open plotlines are followed at once: those that moved last.
    private static let followed = 12

    /// `notes` as they are read, when no more than `room` characters are at a time.
    static func batches(of notes: [Note], room: Int) -> [[Note]] {
        var batches: [[Note]] = []
        var length = 0
        for note in notes {
            length += note.text.count
            if let last = batches.last, last.count < most, length <= room {
                batches[batches.count - 1].append(note)
            } else {
                batches.append([note])
                length = note.text.count
            }
        }
        return batches
    }

    /// Those whoever writes is told of, each under its letter.
    var open: [Plotline] {
        plotlines.filter { !$0.isSettled }.sorted { $0.lastChapter > $1.lastChapter }.prefix(Self.followed).sorted { $0.id < $1.id }
    }

    static func letter(_ place: Int) -> String { String(UnicodeScalar(UInt8(65 + place % 26))) }

    /// How many can come up in `count` chapters. An audiobook has a few that matter, not one for each scene.
    func newOnes(in count: Int) -> Int {
        open.count >= Self.followed - 2 ? 1 : min(count, 4)
    }

    // MARK: - Reading what was written

    /// One line for each step: "A | 12 | what happens | ?", or the question itself where a new one has no letter yet.
    ///
    /// Whoever writes may know the book. A name that none of the notes has comes from somewhere else, and so does a step
    /// that has nothing in common with the note on its chapter: they are left out.
    ///
    /// - Parameters:
    ///   - notes: those just read, as they were given.
    ///   - raw: the same as they are kept, names misheard and all.
    ///   - known: every word told so far, the title of the book and its author included.
    ///   - names: the words of `text` that are names, those a sentence begins with included.
    mutating func read(_ text: String, of notes: [Note], raw: [String], known: Set<String>, names: Set<String> = []) {
        guard let last = notes.last?.number else { return }
        let strangers = names.subtracting(known)
        let (asked, limit, first) = (open.map(\.id), newOnes(in: notes.count), (plotlines.map(\.id).max() ?? -1) + 1)
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: "|").map {
                RecapText.tidy(String($0)).trimmingCharacters(in: CharacterSet(charactersIn: " —–-*_"))
            }.filter { !$0.isEmpty }
            guard fields.count > 2, let number = fields[1].firstMatch(of: /\d+/).flatMap({ Int($0.output) }),
                  let note = notes.first(where: { $0.number == number })?.text else { continue }
            let step = Plotline.Step(
                chapter: number, text: RecapText.sentence(fields[2]), isAnswer: fields.count > 3 && fields[3].contains("!"), readTo: last
            )
            guard Self.isTold(step.text, by: note), Self.names(in: step.text, are: known, not: strangers) else { continue }
            if let place = place(of: fields[0], among: asked) {
                add(step, at: place)
            } else if plotlines.count(where: { $0.id >= first }) < limit, let title = Self.title(fields[0]),
                      Self.isTitleCase(title) || Self.names(in: title, are: known, not: strangers) {
                plotlines.append(Plotline(id: (plotlines.map(\.id).max() ?? -1) + 1, title: title, steps: [step]))
            }
        }
        // Asked and answered in one line, it kept nobody waiting.
        plotlines.removeAll { $0.id >= first && $0.steps.count == 1 && $0.isSettled }
        batches.append(Batch(chapters: notes.map(\.number), notes: raw))
    }

    private mutating func add(_ step: Plotline.Step, at place: Int) {
        if let same = plotlines[place].steps.firstIndex(where: { $0.chapter == step.chapter }) {
            // The answer matters more than what led to it.
            if step.isAnswer, !plotlines[place].steps[same].isAnswer { plotlines[place].steps[same] = step }
        } else {
            plotlines[place].steps.append(step)
            plotlines[place].steps.sort { $0.chapter < $1.chapter }
        }
    }

    /// Which one a line is about: "A", "A. Who poisoned the count?", or the question asked again.
    private func place(of name: String, among asked: [Int]) -> Int? {
        if let match = name.wholeMatch(of: /(?:\p{L}{4,} )?([A-Z])(?:[.):]\s*(.*))?/), let letter = match.1.unicodeScalars.first {
            let index = Int(letter.value) - 65
            if asked.indices.contains(index), let place = plotlines.firstIndex(where: { $0.id == asked[index] }),
               match.2.map({ $0.isEmpty || Self.isSame(String($0), plotlines[place].title) }) ?? true { return place }
        }
        return plotlines.firstIndex { Self.isSame($0.title, name) }
    }

    private static func title(_ text: String) -> String? {
        let title = RecapText.capitalized(text)
        return title.count <= 90 && title.contains(" ") && title.contains(where: \.isLetter) ? title : nil
    }

    /// The beginnings of its words: "poisoned" is "poison" too.
    private static func stems(of text: String, from length: Int) -> Set<Substring> {
        Set(RecapText.words(in: text, from: length).map { $0.prefix(5) })
    }

    private static func isSame(_ title: String, _ other: String) -> Bool {
        let (one, two) = (stems(of: title, from: 4), stems(of: other, from: 4))
        guard !one.isEmpty, !two.isEmpty else { return title.lowercased() == other.lowercased() }
        return Double(one.intersection(two).count) / Double(one.union(two).count) > 0.5
    }

    private static func isTold(_ step: String, by note: String) -> Bool {
        let words = stems(of: step, from: 3)
        return !words.isEmpty && Double(words.intersection(stems(of: note, from: 3)).count) / Double(words.count) >= 0.3
    }

    private static func names(in text: String, are known: Set<String>, not strangers: Set<String>) -> Bool {
        capitalized(in: text).allSatisfy(known.contains) && RecapText.words(in: text, from: 2).isDisjoint(with: strangers)
    }

    /// "Who Poisoned the Count?": capitals that say nothing.
    private static func isTitleCase(_ title: String) -> Bool {
        let count = capitalized(in: title).count
        return count > 2 && count * 2 > RecapText.words(in: title, from: 4).count
    }

    private static func capitalized(in text: String) -> [String] {
        RecapNames.capitalized(in: text).flatMap { RecapText.words(in: $0, from: 2) }
    }
}
