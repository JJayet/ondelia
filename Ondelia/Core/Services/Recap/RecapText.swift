import Foundation
import NaturalLanguage

/// Cuts and cleans the words of a recap. Pure.
enum RecapText {
    /// The transcript in pieces a model can read at once, each ending with a sentence.
    static func pieces(of text: String, limit: Int) -> [String] {
        var pieces: [String] = []
        var piece = ""
        for sentence in sentences(in: text) {
            if !piece.isEmpty, piece.count + sentence.count + 1 > limit {
                pieces.append(piece)
                piece = ""
            }
            // Recognised without a full stop for pages, it has to be cut somewhere.
            var rest = Substring(sentence)
            while rest.count > limit {
                pieces.append(String(rest.prefix(limit)))
                rest = rest.dropFirst(limit)
            }
            piece += piece.isEmpty ? String(rest) : " \(rest)"
        }
        if !piece.isEmpty { pieces.append(piece) }
        return pieces
    }

    static func sentences(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex)
            .map { text[$0].trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// A model's prose without what it was asked to leave out: titles, bullets, "Here is the summary:".
    static func tidy(_ text: String) -> String {
        var lines = text.components(separatedBy: .newlines)
            .map { line in
                line.trimmingCharacters(in: .whitespaces)
                    .replacing(/^(?:[-•*#]+|\d+[.)])\s+/, with: "")
                    .replacing(/\*\*|__/, with: "")
            }
            .filter { !$0.isEmpty }
        if lines.count > 1, let first = lines.first, first.hasSuffix(":") { lines.removeFirst() }
        let joined = lines.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        // Quoted whole.
        for (open, close) in [("\"", "\""), ("“", "”"), ("«", "»")]
        where joined.count > 2 && joined.hasPrefix(open) && joined.hasSuffix(close) && !joined.dropFirst().dropLast().contains(close) {
            return joined.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)
        }
        return joined
    }

    /// The sentences to read: about half a minute, whatever was written.
    ///
    /// - Parameters:
    ///   - given: the first ones, given while the text was being written. They stay as they were: a voice may
    ///     have said them.
    ///   - isWhole: off while it is being written, when its last sentence may not be at its end.
    static func spoken(_ text: String, after given: [String] = [], isWhole: Bool = true) -> [String] {
        var kept = given
        var seconds = given.reduce(0) { $0 + Recap.seconds(toSay: $1) }
        for sentence in sentences(in: tidy(text)).dropLast(isWhole ? 0 : 1).prefix(8).dropFirst(given.count) {
            seconds += Recap.seconds(toSay: sentence)
            // A small model can start over and never stop.
            if kept.contains(sentence) || !kept.isEmpty && seconds > 50 { break }
            kept.append(sentence)
        }
        return kept
    }

    /// A title on a line of its own, then the text. No title when there is none, or when it is a sentence.
    static func titled(_ text: String, isWhole: Bool = true) -> (title: String?, text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let end = text.firstIndex(where: \.isNewline) else {
            // The line may be the title, not written to its end yet.
            return (nil, isWhole ? text : "")
        }
        let line = tidy(String(text[..<end])).trimmingCharacters(in: CharacterSet(charactersIn: " :*#"))
        guard !line.isEmpty, line.count <= 60, let last = line.last, !".!?…".contains(last) else { return (nil, text) }
        return (line, String(text[end...]))
    }

    /// The chapter each sentence was made from, by the words they share. The story is told in order, so none comes
    /// from before the one it follows.
    static func chapters(of sentences: [String], in notes: [(number: Int, text: String)]) -> [Int] {
        guard !notes.isEmpty else { return [] }
        let told = notes.map { words(in: $0.text) }
        // For each sentence and each note, the most words shared so far when the sentence comes from that note.
        var best = [Int](repeating: 0, count: notes.count)
        var origins: [[Int]] = []
        for sentence in sentences {
            let words = words(in: sentence)
            var (from, reach) = ([Int](), [Int]())
            for index in notes.indices {
                let previous = index > 0 && best[from[index - 1]] >= best[index] ? from[index - 1] : index
                from.append(previous)
                reach.append(best[previous] + words.intersection(told[index]).count)
            }
            origins.append(from)
            best = reach
        }
        // The first of the best ones, then back to where each came from.
        var place = best.indices.max { best[$0] < best[$1] || best[$0] == best[$1] && $0 > $1 } ?? 0
        var chapters: [Int] = []
        for from in origins.reversed() {
            chapters.append(notes[place].number)
            place = from[place]
        }
        return chapters.reversed()
    }

    static func capitalized(_ text: String) -> String { text.prefix(1).localizedUppercase + text.dropFirst() }

    /// With its capital and its full stop.
    static func sentence(_ text: String) -> String {
        let text = capitalized(text)
        return text.last.map { ".!?…".contains($0) } == true ? text : text + "."
    }

    /// The words that say something, for comparing: those of `length` letters or more.
    static func words(in text: String, from length: Int = 4) -> Set<String> {
        Set(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }.filter { $0.count >= length }.map(String.init))
    }
}
