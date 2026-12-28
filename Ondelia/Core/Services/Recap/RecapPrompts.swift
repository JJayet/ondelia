import Foundation

/// What is asked of whoever writes, on this device or not. Tried on Apple's model, the one with the least room for
/// mistakes: it copies the notes when it is told to be exact, and makes up an ending when it is asked for one.
extension RecapMind {
    /// For the short recap.
    func question(about notes: [String], in book: RecapBook, goesOn: Bool) -> String {
        "These notes say what happened lately in \(book.line), the oldest first:\n\n\(notes.joined(separator: "\n"))\n\n"
            + brief(of: "note", goesOn: goesOn)
    }

    /// The same, from the chapters themselves.
    func question(about source: RecapSource, in book: RecapBook, goesOn: Bool) -> String {
        source.told(of: book) + brief(of: book.unit.word, goesOn: goesOn)
    }

    private func brief(of piece: String, goesOn: Bool) -> String {
        "Someone comes back to it after many days. Write what a voice reads them before it goes on: "
            + (goesOn
                ? "four or five short sentences, 60 words at most, in the order things happened. Say each thing once. What "
                    + "follows is told after you, so stop with the last \(piece) and do not conclude."
                : "five or six short sentences, 75 words at most, in the order things happened, ending with where things "
                    + "stand. Say each thing once.")
    }

    /// For the last five minutes. `before` are the last notes, to know who is who.
    func lately(_ text: String, after before: [String], in book: RecapBook) -> String {
        (before.isEmpty ? "" : "These notes tell what came before. They are only there for you to understand what follows, so "
            + "do not tell it:\n\n\(before.joined(separator: "\n"))\n\n")
            + "These are the last five minutes heard of \(book.line), word for word as a machine heard them: names may be "
            + "misspelled.\n\n\(text)\n\n"
            + "The listener's mind wandered while they played. Write what a voice tells them before the book goes on: two to four "
            + "short sentences, 50 words at most, in the order things happened. The last one says where things stand as it "
            + "stops: who is there, and what they are doing or speaking of. Say only what these words say, and each thing once."
    }

    /// For one part of the story told from its start: see `RecapText.titled`.
    func part(of notes: [String], in book: RecapBook) -> String {
        "These notes say what happens in one part of \(book.line), in order:\n\n\(fitting(notes).joined(separator: "\n"))\n\n"
            + part(of: "note")
    }

    /// The same, from the chapters themselves.
    func part(of source: RecapSource, in book: RecapBook) -> String { source.told(of: book) + part(of: book.unit.word) }

    private func part(of piece: String) -> String {
        "Write first a line with a title of two to five words for this part, without a full stop. Then, on the next "
            + "line, sum the part up in three or four sentences, 60 words at most. The first sentence is about the first "
            + "\(piece)s, the last sentence is about the last \(piece). Leave out what matters least."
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

    /// See `PlotLedger.read`. `notes` come right after what the `ledger` has.
    func plot(in notes: [PlotLedger.Note], after ledger: PlotLedger, of book: RecapBook) -> String {
        let (open, unit) = (ledger.open, book.unit.word)
        let known = open.enumerated().map { place, plotline in
            "\(PlotLedger.letter(place)). \(plotline.title) \(plotline.steps.last?.text ?? "")"
        }
        let told = notes.map { "\(unit.capitalized) \($0.number): \($0.text)" }.joined(separator: "\n")
        let limit = ledger.newOnes(in: notes.count)
        var request = """
            Follow the plotlines of \(book.line): the questions its story raises and leaves open for a while, such as a mystery, \
            a secret, a threat, a search, a promise or a quarrel.


            """
        if !known.isEmpty {
            request += "These are open, each after its letter, with what was last told of it:\n\n\(known.joined(separator: "\n"))\n\n"
        }
        request += "These notes tell what happens \(ledger.count == 0 ? "first" : "next"), in order:\n\n\(told)\n\n"
        request += known.isEmpty
            ? "Write one line each time a note raises a plotline or moves it forward, "
            : "Write one line each time a note moves a plotline forward, and one for each new plotline a note raises, "
        request += """
            \(limit) new \(limit == 1 ? "one" : "ones") at most, only what matters to the whole story. Each line has four parts with a \
            vertical bar between them: \(known.isEmpty ? "" : "the letter of the plotline, or for a new one ")its question in four to \
            nine words | the number of the \(unit) | what the note on this \(unit) tells of it, in one short sentence | ? if it is \
            still open after that, or ! if the note gives the answer outright
            Say only what the notes say. Never guess an answer or hint at one. If they raise nothing and move nothing forward, \
            write: none
            """
        return request
    }

    /// See `RecapAnswer`. `before` is what was asked and answered already. The notes and the `passages` have half of the
    /// room each.
    func answer(
        to question: String, before: [(question: String, answer: String)], from notes: [(number: Int, text: String)],
        passages: [RecapPassage] = [], in book: RecapBook
    ) -> String {
        let last = max(notes.last?.number ?? 0, passages.last?.chapter ?? 0)
        let known = relevant(notes, to: question, room: passages.isEmpty ? room : room / 2)
            .map { "\(book.unit.word.capitalized) \($0.number): \($0.text)" }.joined(separator: "\n")
        let talk = before.map { "The listener asked: “\($0.question)”\nYou answered: “\($0.answer)”\n\n" }.joined()
        let said = passages.map { "[\($0.chapter)] \($0.text)" }.joined(separator: "\n")
        let source = passages.isEmpty ? "notes" : "notes and passages"
        return "These notes tell \(book.line) so far, up to where the listener is:\n\n\(known)\n\n"
            + (passages.isEmpty ? "" : "These are passages of the book, each after the number of its \(book.unit.word), word for word "
                + "as a machine heard them:\n\n\(said)\n\n")
            + talk
            + "The listener asks: “\(question)”\n\n"
            + "Answer from these \(source) alone, in one or two short sentences, 40 words at most. Then write the number of the "
            + "\(book.unit.word) the answer comes from in brackets, like [12]. The listener stopped at \(book.unit.word) \(last) "
            + "and the book goes on: speak of where things stand at that point, never of the end. The \(source) leave things out: from their silence, "
            + "never conclude that something did not happen, or not yet. When they do not give the answer, say that you find "
            + "nothing about it up to \(book.unit.word) \(last), and write [0]."
    }

    /// Each cut to its share of the room, when together they are too long.
    private func fitting(_ notes: [String]) -> [String] {
        let share = room / max(notes.count, 1)
        return notes.reduce(0) { $0 + $1.count } <= room ? notes : notes.map { String($0.prefix(share)) }
    }

    /// In order, as many as there is room for: first those that share words with the question, then the last ones.
    private func relevant(
        _ notes: [(number: Int, text: String)], to question: String, room: Int
    ) -> [(number: Int, text: String)] {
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
