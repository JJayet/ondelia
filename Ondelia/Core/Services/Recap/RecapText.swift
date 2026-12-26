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
    static func spoken(_ text: String) -> [String] {
        var kept: [String] = []
        var seconds: TimeInterval = 0
        for sentence in sentences(in: tidy(text)).prefix(8) {
            seconds += Recap.seconds(toSay: sentence)
            if !kept.isEmpty, seconds > 50 { break }
            kept.append(sentence)
        }
        return kept
    }
}

/// A name the transcript misheard, put right.
struct NameFix: Equatable, Sendable {
    let heard: String
    let written: String
}

extension [NameFix] {
    /// `text` with every fixed name in it, whole words only: "Ned" leaves "Nedra" alone.
    func applied(to text: String) -> String {
        reduce(text) { text, fix in
            let pattern = "(?<![\\p{L}\\p{N}])\(NSRegularExpression.escapedPattern(for: fix.heard))(?![\\p{L}\\p{N}])"
            return text.replacingOccurrences(
                of: pattern,
                with: NSRegularExpression.escapedTemplate(for: fix.written),
                options: [.regularExpression, .caseInsensitive]
            )
        }
    }
}

/// The names in some notes, for the listener to pick the one to put right.
enum RecapNames {
    /// The most frequent first. Off the main actor: the tagger loads its model the first time.
    @concurrent
    static func names(in notes: [String], limit: Int = 24) async -> [String] {
        var counts: [String: Int] = [:]
        for note in notes {
            for name in names(in: note) { counts[name, default: 0] += 1 }
        }
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(limit).map(\.key)
    }

    private static func names(in note: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = note
        var found: [String] = []
        tagger.enumerateTags(
            in: note.startIndex..<note.endIndex, unit: .word, scheme: .nameType,
            options: [.omitWhitespace, .omitPunctuation, .joinNames]
        ) { tag, range in
            if let tag, [.personalName, .placeName, .organizationName].contains(tag) { found.append(String(note[range])) }
            return true
        }
        return found + capitalized(in: note).filter { name in !found.contains { $0.contains(name) } }
    }

    /// Words with a capital inside a sentence. The tagger misses the names an author made up.
    static func capitalized(in note: String) -> [String] {
        RecapText.sentences(in: note).flatMap { sentence in
            var names: [String] = []
            var name: [Substring] = []
            for (index, word) in sentence.split(separator: " ").enumerated() {
                let bare = word.drop { !$0.isLetter }
                let core = bare.prefix { $0.isLetter || $0 == "-" || $0 == "’" || $0 == "'" }
                // "d’Aronnax", "l’Atlantique": the name is after the apostrophe.
                let proper = core.split(whereSeparator: { "’'".contains($0) }).last { $0.first?.isUppercase == true }
                if index > 0, let proper, proper.count > 1 {
                    name.append(proper)
                    if bare.count == core.count { continue }
                }
                if !name.isEmpty { names.append(name.joined(separator: " ")) }
                name = []
            }
            if !name.isEmpty { names.append(name.joined(separator: " ")) }
            return names
        }
    }
}
