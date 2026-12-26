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

    /// `isCharacter`: about someone who only exists in a story.
    init(_ text: String, isCharacter: Bool = false) {
        var sections: [Section] = []
        var path: [(level: Int, title: String)] = []
        var lines: [String] = []

        func close() {
            let titles = path.map(\.title)
            let sentences = lines.flatMap { RecapText.sentences(in: $0) }.filter(Self.isWhole)
            if !sentences.isEmpty { sections.append(Section(path: titles, sentences: sentences, part: Self.part(of: titles, isCharacter: isCharacter))) }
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
        guard first.isUppercase || first.isNumber || "«“\"".contains(first), ".!?»”)\"".contains(last) else { return false }
        // "Artémis, Bragelonne, 2018 ((en) Artemis, 2017)" ends on a bracket, and is no sentence.
        if last == ")", !".!?»”".contains(sentence.dropLast().last ?? " ") { return false }
        // "1961 : L'Île mystérieuse, film de…", and an edition with its number or its pages, "528 p."
        return sentence.prefixMatch(of: /\d{4}\s*[:–—]/) == nil
            && sentence.firstMatch(of: /\b(?:ISBN|EAN|OCLC)\b|\d\s*pp?\.$/) == nil
    }

    /// What is under a heading about the story is about the story. So is the life of a character, whose
    /// article speaks of "the character" where that of a book tells who is in it.
    static func part(of path: [String], isCharacter: Bool = false) -> Part {
        guard !path.isEmpty else { return .lead }
        let headings = path.map { TitleKey.words(in: $0) }
        if headings.contains(where: { (isCharacter ? life : story).isAny($0) }) { return .story }
        if headings.contains(where: { apparatus.isAny($0) }) { return .apparatus }
        if headings.contains(where: { adaptations.isAny($0) }) { return .other }
        if headings.contains(where: { making.isAny($0) }) { return .making }
        // What a book has to say is said with what happens in it.
        return headings.contains { themes.isAny($0) } ? .story : .other
    }

    /// Words that settle what a section is. Some only do when they are the whole heading: "Histoire" tells
    /// the story, "Histoire du texte" does not.
    private struct Signs {
        let alone: Set<String>
        let anywhere: Set<String>

        func isAny(_ words: [String]) -> Bool {
            // "Notes et références" is nothing more than both.
            let telling = words.filter { !["et", "and"].contains($0) }
            return (!telling.isEmpty && alone.isSuperset(of: telling)) || !anywhere.isDisjoint(with: words)
        }
    }

    private static let story = Signs(
        alone: ["histoire", "story", "recit", "trame", "argument", "contents", "chapitres", "chapters", "cast", "world"],
        anywhere: [
            "resume", "resumes", "synopsis", "intrigue", "personnage", "personnages", "denouement", "plot", "summary",
            "character", "characters", "premise", "ending", "protagonistes", "spoilers", "deroulement", "univers", "setting",
            "fictionnel", "fictif", "fictional", "worldbuilding", "glossaire", "glossary"
        ]
    )
    private static let life = Signs(
        alone: ["histoire", "history", "story", "recit"],
        anywhere: [
            "biographie", "biographies", "biography", "biographical", "vie", "life", "jeunesse", "enfance", "childhood", "mort",
            "death", "famille", "family", "genealogie", "genealogique", "genealogy", "relations", "relationships",
            "apparitions", "appearances", "resume", "synopsis", "intrigue", "plot", "summary", "quest"
        ]
    )
    private static let apparatus = Signs(
        alone: ["notes", "references", "sources", "editions", "annexes", "awards", "prix", "distinctions", "liens", "links"],
        anywhere: [
            "bibliographie", "bibliography", "externes", "external", "articles", "discographie", "filmographie",
            "filmography", "footnotes", "citations", "cited", "traductions", "reading", "also", "discography", "videography"
        ]
    )
    private static let adaptations = Signs(alone: [], anywhere: ["adaptation", "adaptations"])
    private static let themes = Signs(alone: [], anywhere: [
        "theme", "themes", "thematique", "thematiques", "analyse", "analyses", "analysis", "interpretation", "interpretations",
        "reference", "references"
    ])
    private static let making = Signs(
        alone: ["history", "legacy", "posterite"],
        anywhere: [
            "background", "title", "writing", "development", "inspiration", "inspirations", "conception", "composition",
            "creation", "origin", "origins", "genese", "titre", "contexte", "origine", "origines", "publication",
            "redaction", "ecriture", "developpement", "modele", "modeles", "influence", "influences", "naming", "name", "etymology", "nom", "etymologie",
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

    /// Where a character's name comes from. Never from their story: the listener has not finished the book,
    /// and names are often what it hides.
    var aboutTheName: [String] {
        let told = sections.filter { $0.part != .story && $0.part != .apparatus }
        let headed = told.filter { $0.path.contains { !Self.naming.isDisjoint(with: TitleKey.words(in: $0)) } }.flatMap(\.sentences)
        guard headed.isEmpty else { return headed }
        return told.flatMap { section in
            section.sentences.filter {
                let words = Set(TitleKey.words(in: $0))
                return !Self.tongues.isDisjoint(with: words)
                    || (section.part != .other && !Self.naming.isDisjoint(with: words) && !Self.meaning.isDisjoint(with: words))
            }
        }
    }

    private static let naming: Set<String> = ["nom", "name", "naming", "named", "nomme", "prenom", "etymologie", "etymology", "names"]
    /// "Nemo, du latin…": enough to know that a name is explained.
    private static let tongues: Set<String> = ["latin", "grec", "greek", "etymologie", "etymology"]
    private static let meaning: Set<String> = [
        "signifie", "means", "meaning", "inspired", "inspire", "reference", "derived", "origine", "origin",
        "allusion", "hommage", "tribute", "anagram", "anagramme"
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
