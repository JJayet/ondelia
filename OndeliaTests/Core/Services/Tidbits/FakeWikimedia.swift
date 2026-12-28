import Foundation
import Testing

/// Every suite that asks Wikimedia is in here, one test at a time: the app insists on its hosts, so the
/// stand-ins share them.
@Suite("Tidbits: Wikimedia", .serialized)
enum WikimediaTests {}

/// Wikidata and Wikipedia, as far as the tidbits speak to them, knowing Jules Verne and little else.
enum FakeWikimedia {
    static let hosts = ["www.wikidata.org", "query.wikidata.org", "fr.wikipedia.org", "en.wikipedia.org"]

    /// The answer to a request, as JSON. Nil when there is none.
    static func answer(to url: URL) -> String? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let parameters = Dictionary(items.map { ($0.name, $0.value ?? "") }) { first, _ in first }
        switch url.host() {
        case "www.wikidata.org": return people(named: parameters["search"] ?? "")
        case "query.wikidata.org":
            let query = parameters["query"] ?? ""
            // Which things, the best known first, then what is known of them.
            if query.contains("ORDER BY") {
                if query.contains("wdt:P50 ?author") { return list(works, by: "author", asked: query) }
                if query.contains("pq:P453") { return list(roles, by: "character", asked: query) }
                return list(things.filter { $0.owner == "Q183565" }, by: "book", asked: query)
            }
            return facts(of: query.contains("skos:altLabel") ? works : query.contains("wdt:P580") ? roles : things, asked: query)
        case "fr.wikipedia.org": return article(french[parameters["titles"] ?? ""])
        case "en.wikipedia.org": return article(english[parameters["titles"] ?? ""])
        default: return nil
        }
    }

    // MARK: - Who

    private static func people(named name: String) -> String {
        let found: [(String, String)] = switch name {
        case "Jules Verne": [("Q33977", "Jules Verne"), ("Q900", "Jules Verne")]
        case "Emma Voix": [("Q700", "Emma Voix"), ("Q701", "Emma Voix"), ("Q702", "Emma Voixier")]
        case "Rose Lit": [("Q720", "Rose Lit"), ("Q721", "Rose Lit")]
        case "Paul Double": [("Q710", "Paul Double"), ("Q711", "Paul Double")]
        default: []
        }
        let search = found.map { #"{"id": "\#($0.0)", "label": "\#($0.1)", "match": {"type": "label", "language": "fr", "text": "\#($0.1)"}}"# }
        return #"{"search": [\#(search.joined(separator: ", "))], "success": 1}"#
    }

    // MARK: - What

    private struct Row {
        let owner: String
        let item: String
        let links: Int
        let key: String
        let value: String
        var language: String?
    }

    /// One item's facts: "label@fr": "De la Terre à la Lune". Its owner is who wrote it, who is in it, or the
    /// book it is in.
    private static func facts(_ item: String, _ links: Int, of owner: String = "", _ facts: KeyValuePairs<String, String>) -> [Row] {
        facts.map { key, value in
            let parts = key.split(separator: "@").map(String.init)
            return Row(
                owner: owner, item: item, links: links, key: parts[0], value: value,
                language: parts.count > 1 ? parts[1] : nil
            )
        }
    }

    private static func list(_ rows: [Row], by owner: String, asked query: String) -> String {
        var seen: Set<String> = []
        return table(rows.sorted { $0.links > $1.links }.compactMap { row in
            guard query.contains("wd:\(row.owner) "), seen.insert(row.owner + row.item).inserted else { return nil }
            return [owner: thing(row.owner), "item": thing(row.item), "links": #"{"type": "literal", "value": "\#(row.links)"}"#]
        })
    }

    private static func facts(of rows: [Row], asked query: String) -> String {
        table(rows.filter { query.contains("wd:\($0.item) ") }.map { row in
            let language = row.language.map { #""xml:lang": "\#($0)", "# } ?? ""
            let isThing = row.value.wholeMatch(of: /Q\d+/) != nil
            return [
                "item": thing(row.item), "key": #"{"type": "literal", "value": "\#(row.key)"}"#,
                "value": isThing ? thing(row.value) : #"{"type": "literal", \#(language)"value": "\#(row.value)"}"#
            ].merging(row.key == "actor" ? ["character": thing(row.owner)] : [:]) { $1 }
        })
    }

    private static func thing(_ id: String) -> String { #"{"type": "uri", "value": "http://www.wikidata.org/entity/\#(id)"}"# }

    private static func table(_ rows: [[String: String]]) -> String {
        let bindings = rows.map { row in "{\(row.map { "\"\($0)\": \($1)" }.joined(separator: ", "))}" }
        return #"{"head": {"vars": []}, "results": {"bindings": [\#(bindings.joined(separator: ", "))]}}"#
    }

    private static let works: [Row] =
        facts("Q183565", 110, of: "Q33977", [
            "label@fr": "Vingt Mille Lieues sous les mers", "label@en": "Twenty Thousand Leagues Under the Seas",
            "alias@en": "20,000 Leagues Under the Sea", "date": "1870-01-01T00:00:00Z", "date": "1869-03-20T00:00:00Z",
            "kind": "Q7725634", "character": "Q207189", "character": "Q800"
        ])
        + facts("Q46758", 90, of: "Q33977", [
            "label@fr": "Le Tour du monde en quatre-vingts jours", "date": "1872-01-01T00:00:00Z", "kind": "Q7725634"
        ])
        + facts("Q223131", 80, of: "Q33977", [
            "label@fr": "L’Île mystérieuse", "label@en": "The Mysterious Island", "date": "1875-01-01T00:00:00Z",
            "kind": "Q7725634", "character": "Q207189"
        ])
        + facts("Q850", 60, of: "Q33977", ["label@fr": "Voyages extraordinaires", "kind": "Q277759"])
        + facts("Q851", 5, of: "Q33977", ["label@fr": "Une ville flottante, nouvelle", "kind": "Q49084"])
        // The same book again, as a translation of its own.
        + facts("Q852", 2, of: "Q33977", ["label@fr": "Le Tour du Monde en Quatre-vingts Jours", "kind": "Q571"])
        // And as another, known by nothing but its title.
        + facts("Q853", 2, of: "Q33977", ["original@pt": "A Volta ao Mundo em 80 Dias", "kind": "Q571"])
        // Another Jules Verne, who wrote something else.
        + facts("Q901", 1, of: "Q900", ["label@fr": "Manuel de menuiserie", "kind": "Q571"])

    private static let things: [Row] =
        facts("Q33977", 200, [
            "label@mul": "Jules Verne", "about@fr": "écrivain français (1828-1905)", "born": "1828-02-08T00:00:00Z",
            "died": "1905-03-24T00:00:00Z", "kind": "Q5", "occupation": "Q36180", "article@fr": "Jules Verne", "article@en": "Jules Verne"
        ])
        + facts("Q183565", 110, ["label@fr": "Vingt Mille Lieues sous les mers", "article@fr": "Vingt Mille Lieues sous les mers"])
        + facts("Q207189", 45, of: "Q183565", [
            "label@fr": "Capitaine Nemo", "label@en": "Captain Nemo", "kind": "Q95074", "creator@fr": "Jules Verne",
            "article@fr": "Capitaine Nemo", "article@en": "Captain Nemo"
        ])
        // Without an article of his own, then a real person.
        + facts("Q800", 3, of: "Q183565", ["label@fr": "Ned Land", "kind": "Q95074"])
        + facts("Q801", 150, of: "Q183565", ["label@fr": "Abraham Lincoln", "kind": "Q5", "article@fr": "Abraham Lincoln"])
        + facts("Q700", 4, ["label@fr": "Emma Voix", "about@fr": "comédienne française", "born": "1975-01-01T00:00:00Z", "kind": "Q5",
                            "occupation": "Q33999", "article@fr": "Emma Voix"])
        + facts("Q701", 9, ["label@fr": "Emma Voix", "about@fr": "footballeuse", "kind": "Q5", "occupation": "Q937857", "article@fr": "Emma Voix (football)"])
        + facts("Q710", 4, ["label@fr": "Paul Double", "kind": "Q5", "occupation": "Q33999", "article@fr": "Paul Double"])
        // An actor of that name, and someone who reads books for a living.
        + facts("Q720", 30, ["label@fr": "Rose Lit", "kind": "Q5", "occupation": "Q33999", "article@fr": "Rose Lit (actrice)"])
        + facts("Q721", 2, ["label@fr": "Rose Lit", "about@fr": "narratrice de livres audio", "kind": "Q5", "occupation": "Q20856740"])
        + facts("Q711", 4, ["label@fr": "Paul Double", "kind": "Q5", "occupation": "Q2405480", "article@fr": "Paul Double (doublage)"])

    private static let roles: [Row] =
        facts("Q1", 40, of: "Q207189", [
            "label@fr": "Vingt mille lieues sous les mers", "date": "1954-12-23T00:00:00Z", "date": "1955-09-01T00:00:00Z", "kind": "Q11424",
            "actor@fr": "James Mason", "actor@en": "James Mason"
        ])
        + facts("Q2", 12, of: "Q207189", ["label@en": "Nautilus", "date": "2024-01-01T00:00:00Z", "kind": "Q5398426", "actor@mul": "Shazad Latif"])
        // One evening of that series, which is on the list already.
        + facts("Q5", 2, of: "Q207189", ["label@en": "Tourbillon", "date": "2024-02-01T00:00:00Z", "kind": "Q21191270"])
        + facts("Q3", 30, of: "Q207189", ["label@fr": "La Ligue des gentlemen extraordinaires", "date": "2003-01-01T00:00:00Z", "kind": "Q11424"])
        // Known to exist, and nothing to show of it.
        + facts("Q4", 1, of: "Q207189", ["date": "1916-01-01T00:00:00Z", "kind": "Q11424"])

    // MARK: - Articles

    private static func article(_ text: String?) -> String {
        guard let text, let data = try? JSONEncoder().encode(text) else {
            return #"{"query": {"pages": [{"title": "?", "missing": true}]}}"#
        }
        return #"{"query": {"pages": [{"pageid": 1, "title": "x", "extract": \#(String(decoding: data, as: UTF8.self))}]}}"#
    }

    static let french = [
        "Vingt Mille Lieues sous les mers": """
            Vingt Mille Lieues sous les mers est un roman d'aventures de Jules Verne, paru en 1869 et 1870.

            == Résumé ==
            Le professeur Aronnax découvre que le monstre est un sous-marin, et le Nautilus finit dans le maelström.

            == Genèse du roman ==
            === Origine ===
            L'idée du roman vient aussi de George Sand, qui écrit à Jules Verne en juillet 1865.
            Le Nautilus reprend le nom du sous-marin de Robert Fulton, mis au point en 1797.

            == Références ==
            Jean-Paul Dekiss, Jules Verne l'enchanteur, éditions du Félin, Paris, 1999.
            """,
        "Capitaine Nemo": """
            Le capitaine Nemo est un personnage de fiction créé par Jules Verne.

            == Nom ==
            Nemo signifie « personne » en latin, le nom qu'Ulysse donne au cyclope dans l'Odyssée.

            == Création du personnage ==
            Jules Verne voulait en faire un aristocrate polonais, ce que son éditeur Hetzel a refusé.
            """,
        "Jules Verne": """
            Jules Verne, né le 8 février 1828 à Nantes, est un écrivain français.

            == Biographie ==
            Jules Verne écrit Vingt Mille Lieues sous les mers à bord de son bateau, le Saint-Michel, au Crotoy.
            Son éditeur Hetzel et lui en discutent par lettres pendant deux ans, de 1867 à 1869.
            """,
        "Emma Voix": "Emma Voix, née en 1975 à Lyon, est une comédienne française connue pour ses lectures à voix haute."
    ]

    static let english = [
        "Captain Nemo": "Captain Nemo is a character created by the French novelist Jules Verne for two of his novels."
    ]
}
