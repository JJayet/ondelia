import Foundation
import NaturalLanguage

/// A name the transcript misheard, put right.
struct NameFix: Equatable, Sendable {
    let heard: String
    let written: String

    /// Built once for each fix: a transcript asks for it at every sentence.
    nonisolated(unsafe) private static let known = NSCache<NSString, NSRegularExpression>()

    /// The right name is looked for too, and stays as it is: "Ned", put right as "Ned Land", is not to become
    /// "Ned Land Land" the second time.
    var expression: NSRegularExpression? {
        let names = [written, heard].map(Self.pattern).joined(separator: "|")
        if let known = Self.known.object(forKey: names as NSString) { return known }
        let pattern = "(?<![\\p{L}\\p{N}])(?:\(names))(?![\\p{L}\\p{N}])"
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        Self.known.setObject(expression, forKey: names as NSString)
        return expression
    }

    /// In any case, except for the capital of a name that is a single word: "Rose" leaves "a rose" alone.
    private static func pattern(for name: String) -> String {
        guard let first = name.first, first.isUppercase, !name.contains(where: \.isWhitespace) else {
            return NSRegularExpression.escapedPattern(for: name)
        }
        let (capital, rest) = (String(first), String(name.dropFirst()))
        return "(?-i:\(NSRegularExpression.escapedPattern(for: capital)))" + NSRegularExpression.escapedPattern(for: rest)
    }
}

extension [NameFix] {
    /// `text` with every fixed name in it, whole words only: "Ned" leaves "Nedra" alone.
    func applied(to text: String) -> String {
        reduce(text) { text, fix in
            fix.expression?.stringByReplacingMatches(
                in: text, range: NSRange(text.startIndex..., in: text),
                withTemplate: NSRegularExpression.escapedTemplate(for: fix.written)
            ) ?? text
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

    /// The words of the people and places the tagger finds in some lines. At the start of a sentence, where a capital
    /// says nothing, it is the only one to tell. Off the main actor, for the same reason.
    @concurrent
    static func words(ofNamesIn lines: [String]) async -> Set<String> {
        lines.reduce(into: []) { words, line in
            for name in tagged(in: line, as: [.personalName, .placeName]) { words.formUnion(RecapText.words(in: name, from: 2)) }
        }
    }

    private static func names(in note: String) -> [String] {
        let found = tagged(in: note, as: [.personalName, .placeName, .organizationName])
        return found + capitalized(in: note).filter { name in !found.contains { $0.contains(name) } }
    }

    private static func tagged(in note: String, as kinds: [NLTag]) -> [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = note
        var found: [String] = []
        tagger.enumerateTags(
            in: note.startIndex..<note.endIndex, unit: .word, scheme: .nameType,
            options: [.omitWhitespace, .omitPunctuation, .joinNames]
        ) { tag, range in
            if let tag, kinds.contains(tag) { found.append(String(note[range])) }
            return true
        }
        return found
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
