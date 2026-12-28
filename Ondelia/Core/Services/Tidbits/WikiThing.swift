import Foundation

/// Everything Wikidata says about one thing.
struct WikiThing: Equatable, Sendable {
    let id: String
    /// How many Wikipedias have an article about it: the best sign there is of how well known it is.
    let links: Int
    /// Who it was asked about: the author of a work, the character of a film.
    let owner: String
    private let facts: [String: [WikiAPI.Fact]]

    /// The things on `list`, in its order, with what `facts` say of each.
    static func all(on list: [WikiAPI.Fact], of owner: String = "", knowing facts: [WikiAPI.Fact]) -> [WikiThing] {
        let known = Dictionary(grouping: facts) { $0["item"] }
        var seen: Set<String> = []
        return list.compactMap { row in
            guard seen.insert("\(row[owner]) \(row["item"])").inserted else { return nil }
            // Who plays a character in a film says nothing of another one in it.
            let facts = known[row["item"], default: []].filter { $0[owner].isEmpty || $0[owner] == row[owner] }
            return WikiThing(id: row["item"], links: Int(row["links"]) ?? 0, owner: row[owner], facts: facts)
        }
    }

    init(id: String, links: Int = 0, owner: String = "", facts: [WikiAPI.Fact]) {
        self.id = id
        self.links = links
        self.owner = owner
        self.facts = Dictionary(grouping: facts) { $0["key"] }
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
