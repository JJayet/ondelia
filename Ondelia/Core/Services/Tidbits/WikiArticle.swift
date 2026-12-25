import Foundation

/// An article cut into sentences, each knowing what part of the article it comes from: a tidbit about a
/// book must never come from the part that tells its story.
struct WikiArticle: Sendable {
    struct Section: Equatable, Sendable {
        /// The headings over it, the widest first; empty for the lead.
        let path: [String]
        let sentences: [String]
        let part: Part
    }

    enum Part: Equatable, Sendable {
        /// Why and how: where the best of it is.
        case making
        case other
        case lead
        /// What happens in the book, and to whom.
        case story
        /// References, links, lists of editions.
        case apparatus
    }

    let sections: [Section]

    init(_ text: String) {
        var sections: [Section] = []
        var path: [(level: Int, title: String)] = []
        var lines: [String] = []

        func close() {
            let titles = path.map(\.title)
            let sentences = lines.flatMap { RecapText.sentences(in: $0) }.filter(Self.isWhole)
            if !sentences.isEmpty { sections.append(Section(path: titles, sentences: sentences, part: Self.part(of: titles))) }
            lines = []
        }

        for line in text.components(separatedBy: .newlines) {
            guard let heading = line.wholeMatch(of: /(=+)\s*(.+?)\s*=+\s*/) else {
                lines.append(line)
                continue
            }
            close()
            let level = heading.output.1.count
            path.removeAll { $0.level >= level }
            path.append((level, String(heading.output.2)))
        }
        close()
        self.sections = sections
    }

    /// Not a caption, an entry of a list, or a sentence too long to be told in one breath.
    private static func isWhole(_ sentence: String) -> Bool {
        guard (40...500).contains(sentence.count), let first = sentence.first, let last = sentence.last else { return false }
        return !first.isLowercase && ".!?»”)\"".contains(last)
    }

    /// What is under a heading about the story is about the story.
    static func part(of path: [String]) -> Part {
        guard !path.isEmpty else { return .lead }
        let headings = path.map { TitleKey.words(in: $0) }
        if headings.contains(where: { story.isAny($0) }) { return .story }
        if headings.contains(where: { apparatus.isAny($0) }) { return .apparatus }
        return headings.contains { making.isAny($0) } ? .making : .other
    }

    /// Words that settle what a section is. Some only do when they are the whole heading: "Histoire" tells
    /// the story, "Histoire du texte" does not.
    private struct Signs {
        let alone: Set<String>
        let anywhere: Set<String>

        func isAny(_ words: [String]) -> Bool {
            (words.count == 1 && alone.contains(words[0])) || !anywhere.isDisjoint(with: words)
        }
    }

    private static let story = Signs(
        alone: ["histoire", "story", "recit", "trame", "argument", "contents", "chapitres", "chapters", "cast", "univers", "setting"],
        anywhere: [
            "resume", "resumes", "synopsis", "intrigue", "personnage", "personnages", "denouement", "plot", "summary",
            "character", "characters", "premise", "ending", "protagonistes", "spoilers", "deroulement"
        ]
    )
    private static let apparatus = Signs(
        alone: ["notes", "sources", "editions", "annexes", "awards", "prix", "distinctions", "liens", "links"],
        anywhere: [
            "references", "bibliographie", "bibliography", "externes", "external", "articles", "discographie", "filmographie",
            "filmography", "footnotes", "citations", "traductions", "reading", "also", "discography", "videography"
        ]
    )
    private static let making = Signs(
        alone: ["history", "legacy", "posterite"],
        anywhere: [
            "background", "title", "writing", "development", "inspiration", "inspirations", "conception", "composition",
            "creation", "origin", "origins", "genese", "titre", "contexte", "origine", "origines", "publication",
            "redaction", "ecriture", "influence", "influences", "naming", "name", "etymology", "nom", "etymologie",
            "concept", "context"
        ]
    )

    // MARK: - What to read for a purpose

    /// About how the book was made and what became of it, the most promising first. Never from its story.
    var aroundTheBook: [String] { sentences(in: [.making]) + sentences(in: [.other]) + sentences(in: [.lead]) }

    /// About someone real: who they are first.
    var aboutThePerson: [String] { sentences(in: [.lead]) + sentences(in: [.making, .other]) }

    /// Those that name one of `names`, each with the next one, which often says the rest.
    func mentioning(_ names: [String], limit: Int = 12) -> [String] {
        let wanted = names.map { TitleKey.words(in: $0) }.filter { $0.joined().count > 3 }
        var kept: [String] = []
        for section in sections where section.part != .story && section.part != .apparatus {
            var isNext = false
            for sentence in section.sentences {
                let isNamed = wanted.contains { TitleKey.words(in: sentence).contains(run: $0) }
                if isNamed || isNext { kept.append(sentence) }
                isNext = isNamed
            }
        }
        return Array(kept.prefix(limit))
    }

    /// Where a character's name comes from.
    var aboutTheName: [String] {
        let headed = sections.filter { $0.path.contains { !Self.naming.isDisjoint(with: TitleKey.words(in: $0)) } }.flatMap(\.sentences)
        guard headed.isEmpty else { return headed }
        return sections.filter { $0.part != .apparatus }.flatMap(\.sentences).filter {
            let words = Set(TitleKey.words(in: $0))
            return !Self.naming.isDisjoint(with: words) && !Self.meaning.isDisjoint(with: words)
        }
    }

    private static let naming: Set<String> = ["nom", "name", "naming", "named", "nomme", "prenom", "etymologie", "etymology", "names"]
    private static let meaning: Set<String> = [
        "latin", "grec", "greek", "signifie", "means", "meaning", "etymologie", "etymology", "vient", "inspired", "inspire",
        "reference", "derived", "veut", "sens", "origine", "origin", "allusion", "hommage", "tribute", "anagram", "anagramme"
    ]

    /// What the author made of a character, story included: it is for the end of the book.
    func aboutTheMaking(by author: String) -> [String] {
        let name = Array(TitleKey.words(in: author).suffix(1))
        let named = Set(aboutTheName)
        return (sentences(in: [.making]) + sentences(in: [.other, .lead, .story]).filter {
            TitleKey.words(in: $0).contains(run: name)
        }).filter { !named.contains($0) }
    }

    private func sentences(in parts: Set<Part>) -> [String] {
        sections.filter { parts.contains($0.part) }.flatMap(\.sentences)
    }
}

extension [String] {
    /// Whether these words hold those, one after the other.
    func contains(run words: [String]) -> Bool {
        guard !words.isEmpty, words.count <= count else { return false }
        return (0...(count - words.count)).contains { self[$0..<($0 + words.count)].elementsEqual(words) }
    }
}
