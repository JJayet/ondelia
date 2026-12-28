import Foundation

/// Somebody in the story, as the notes speak of them.
struct RecapPerson: Codable, Equatable, Identifiable, Sendable {
    var name: String
    /// "The Canadian harpooner"
    var role: String
    var about: String
    /// The last chapter whose note speaks of them.
    var lastChapter: Int?

    var id: String { name }

    func fixed(by fixes: [NameFix]) -> RecapPerson {
        RecapPerson(
            name: fixes.applied(to: name), role: fixes.applied(to: role), about: fixes.applied(to: about),
            lastChapter: lastChapter
        )
    }

    /// "Aronnax" of "Professor Aronnax": what the transcript may have misheard. Nil for "The mate of the Nautilus".
    var properName: String? {
        var words = name.split(separator: " ")[...]
        var isDescription = false
        while let word = words.first {
            let lowered = word.lowercased().replacingOccurrences(of: "’", with: "'")
            if isDescription, Self.links.contains(lowered) || lowered.hasPrefix("d'") { return nil }
            if Self.isCapital(word), !Self.titles.contains(lowered) { break }
            isDescription = isDescription || !Self.titles.contains(lowered)
            words = words.dropFirst()
        }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }

    /// What the notes call them.
    private var shortName: String {
        let words = name.split(separator: " ")
        return properName ?? (words.count > 1 && Self.articles.contains(words[0].lowercased()) ? words.dropFirst() : words[...])
            .joined(separator: " ")
    }

    private static let articles: Set<String> = ["le", "la", "les", "the"]
    private static let links: Set<String> = ["de", "du", "des", "of", "from", "in", "on", "à", "au"]
    private static let titles: Set<String> = articles.union([
        "mr", "mr.", "mrs", "mrs.", "ms", "ms.", "miss", "dr", "dr.", "m.", "mme", "monsieur", "madame", "mademoiselle", "captain",
        "professor", "doctor", "commander", "capitaine", "professeur", "docteur", "commandant"
    ])

    private static func isCapital(_ word: Substring) -> Bool {
        word.split { "’'".contains($0) }.last?.first?.isUppercase == true
    }

    // MARK: - Reading what was written

    /// One on each line: "Name | role | about". A line that is not that is left out, and so is whoever the notes do
    /// not name.
    static func people(in text: String, from notes: [(number: Int, text: String)], isWhole: Bool = true) -> [RecapPerson] {
        var people: [RecapPerson] = []
        for line in text.split(whereSeparator: \.isNewline).dropLast(isWhole ? 0 : 1) {
            let fields = line.split(separator: "|", omittingEmptySubsequences: true).map {
                RecapText.tidy(String($0)).trimmingCharacters(in: CharacterSet(charactersIn: " —–-*:"))
            }.filter { !$0.isEmpty }
            guard fields.count >= 2, fields[0].count <= 40 else { continue }
            var person = RecapPerson(name: capitalized(fields[0]), role: "", about: "")
            // "A man", "Un homme d'équipage": nobody in particular.
            guard !isAnyone(person.name) || person.properName != nil,
                  let last = notes.last(where: { mentions(person.shortName, $0.text) }) else { continue }
            person.role = fields.count > 2 ? capitalized(fields[1]) : ""
            person.about = sentence(fields[fields.count > 2 ? 2 : 1])
            person.lastChapter = last.number
            // "Ned", after "Ned Land".
            guard !people.contains(where: { $0.isSame(as: person) }) else { continue }
            people.append(person)
        }
        return people
    }

    func isSame(as other: RecapPerson) -> Bool {
        Self.mentions(shortName, other.name) || Self.mentions(other.shortName, name)
    }

    private static func isAnyone(_ name: String) -> Bool {
        ["un ", "une ", "des ", "a ", "an ", "some "].contains { name.lowercased().hasPrefix($0) }
    }

    private static func capitalized(_ text: String) -> String { text.prefix(1).localizedUppercase + text.dropFirst() }

    private static func sentence(_ text: String) -> String {
        let text = capitalized(text)
        return text.last.map { ".!?…".contains($0) } == true ? text : text + "."
    }

    private static func mentions(_ name: String, _ text: String) -> Bool {
        text.range(
            of: "(?<![\\p{L}\\p{N}])\(NSRegularExpression.escapedPattern(for: name))(?![\\p{L}\\p{N}])",
            options: [.regularExpression, .caseInsensitive, .diacriticInsensitive]
        ) != nil
    }
}
