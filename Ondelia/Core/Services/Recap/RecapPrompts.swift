import Foundation

/// What is asked of whoever writes, on this device or not. Tried on Apple's model, the one with the least room for
/// mistakes: it copies the notes when it is told to be exact, and makes up an ending when it is asked for one.
extension RecapMind {
    /// For the short recap.
    func question(about notes: [String], in book: RecapBook, goesOn: Bool) -> String {
        "These notes say what happened lately in \(book.line), the oldest first:\n\n\(notes.joined(separator: "\n"))\n\n"
            + "Someone comes back to it after many days. Write what a voice reads them before it goes on: "
            + (goesOn
                ? "four or five short sentences, 60 words at most, in the order things happened. Say each thing once. What "
                    + "follows is told after you, so stop with the last note and do not conclude."
                : "five or six short sentences, 75 words at most, in the order things happened, ending with where things "
                    + "stand. Say each thing once.")
    }

    /// For one part of the story told from its start: see `RecapText.titled`.
    func part(of notes: [String], in book: RecapBook) -> String {
        "These notes say what happens in one part of \(book.line), in order:\n\n\(fitting(notes).joined(separator: "\n"))\n\n"
            + "Write first a line with a title of two to five words for this part, without a full stop. Then, on the next "
            + "line, sum the part up in three or four sentences, 60 words at most. The first sentence is about the first "
            + "notes, the last sentence is about the last note. Leave out what matters least."
    }

    /// See `RecapPerson.people`.
    func people(in notes: [String], of book: RecapBook) -> String {
        "These notes tell \(book.line) so far, in order:\n\n\(notes.joined(separator: "\n"))\n\n"
            + "Who is in this story? One line for each character these notes name, eight at most, the most important first. "
            + "Each line has three parts with a vertical bar between them: their name | who they are, in two to five words | "
            + "what they want or did so far, in one whole sentence\n"
            + "Each character once. Say only what the notes say. No line for a ship, a place or an animal, or for somebody "
            + "without a name."
    }

    /// See `RecapAnswer`. `before` is what was asked and answered already.
    func answer(
        to question: String, before: [(question: String, answer: String)], from notes: [(number: Int, text: String)],
        in book: RecapBook
    ) -> String {
        let last = notes.last?.number ?? 0
        let known = relevant(notes, to: question).map { "Chapter \($0.number): \($0.text)" }.joined(separator: "\n")
        let talk = before.map { "The listener asked: “\($0.question)”\nYou answered: “\($0.answer)”\n\n" }.joined()
        return "These notes tell \(book.line) so far, up to where the listener is:\n\n\(known)\n\n\(talk)"
            + "The listener asks: “\(question)”\n\n"
            + "Answer from these notes alone, in one or two short sentences, 40 words at most. Then write the number of the "
            + "chapter the answer comes from in brackets, like [12]. The listener stopped at chapter \(last) and the book goes "
            + "on: speak of where things stand at that point, never of the end. Asked whether something happens that the "
            + "notes do not tell, say that it has not happened so far. Asked anything else they do not tell, say that the "
            + "book has not told it yet. In both cases write [0]."
    }

    /// Each cut to its share of the room, when together they are too long.
    private func fitting(_ notes: [String]) -> [String] {
        let share = room / max(notes.count, 1)
        return notes.reduce(0) { $0 + $1.count } <= room ? notes : notes.map { String($0.prefix(share)) }
    }

    /// In order, as many as there is room for: first those that share words with the question, then the last ones.
    private func relevant(_ notes: [(number: Int, text: String)], to question: String) -> [(number: Int, text: String)] {
        let asked = RecapText.words(in: question)
        let ranked = notes.map { (note: $0, shared: RecapText.words(in: $0.text).intersection(asked).count) }
            .sorted { ($0.shared, $0.note.number) > ($1.shared, $1.note.number) }
        var left = room
        return ranked.prefix { ranked in
            left -= ranked.note.text.count + 14
            return left >= 0
        }.map(\.note).sorted { $0.number < $1.number }
    }
}
