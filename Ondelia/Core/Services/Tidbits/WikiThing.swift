import Foundation

/// Everything one answer of Wikidata says about one thing.
struct WikiThing: Equatable, Sendable {
    let id: String
    /// How many Wikipedias have an article about it: the best sign there is of how well known it is.
    let links: Int
    /// Who it was asked about: the author of a work, the character of a film.
    let owner: String
    private var facts: [String: [WikiAPI.Fact]] = [:]

    /// The things in `rows`, in the order they come.
    static func all(in rows: [WikiAPI.Fact], of owner: String = "") -> [WikiThing] {
        var things: [WikiThing] = []
        var places: [String: Int] = [:]
        for row in rows {
            let key = "\(row[owner]) \(row["item"])"
            let place = places[key] ?? things.count
            if place == things.count {
                places[key] = place
                things.append(WikiThing(id: row["item"], links: Int(row["links"]) ?? 0, owner: row[owner]))
            }
            things[place].facts[row["key"], default: []].append(row)
        }
        return things
    }

    init(id: String, links: Int, owner: String) {
        self.id = id
        self.links = links
        self.owner = owner
    }

    func values(_ key: String) -> [String] { facts[key, default: []].map { $0["value"] } }

    func has(_ kinds: Set<String>, as key: String = "kind") -> Bool { !kinds.isDisjoint(with: values(key)) }

    /// In the first of `languages` it is known in. A name that is the same everywhere will do for any.
    func text(_ key: String, in languages: [String]) -> String? {
        let known = facts[key, default: []]
        return languages.lazy.compactMap { language in known.first { $0.language == language } }.first?["value"]
            ?? known.first { $0.language == "mul" }?["value"]
    }

    /// The earliest: a book is published once in each country.
    func year(_ key: String) -> Int? {
        values(key).compactMap { value in
            let isBefore = value.hasPrefix("-")
            return value.split(separator: "-").first.flatMap { Int($0) }.map { isBefore ? -$0 : $0 }
        }.min()
    }

    var isCharacter: Bool { facts.values.contains { $0.contains { $0["isCharacter"] == "yes" } } }

    /// Its articles, in the first of `languages` first.
    func articles(in languages: [String]) -> [Tidbits.Article] {
        languages.compactMap { language in
            facts["article", default: []].first { $0.language == language }
                .map { Tidbits.Article(language: language, title: $0["value"]) }
        }
    }

    /// Everything it is called.
    var names: [String] {
        (values("label") + values("original") + values("alias")).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}
