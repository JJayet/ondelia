import Foundation

/// The questions asked of Wikidata, in SPARQL. They hold nothing but its own numbers and languages. Each
/// answer is a list of facts, `key` saying what `value` is: one question brings everything about many
/// things, without a row for every combination.
enum WikiQueries {
    /// Wikidata's numbers for the kinds of things told apart here.
    enum Kind {
        static let human = "Q5"
        static let edition = "Q3331189"
        static let article = "Q13442814"
        static let audiovisual = "Q2431196"
        static let miniseries = "Q1259759"
        /// Television: series, animated, anime.
        static let shows: Set<String> = ["Q5398426", "Q581714", "Q63952888", "Q117467246"]
        /// Several books under one name: a series of books, of novels, a trilogy.
        static let bookSeries: Set<String> = ["Q277759", "Q1667921", "Q13593966"]
        /// Too short to be an audiobook by themselves: a short story, a poem, an article.
        static let shortWorks: Set<String> = ["Q49084", "Q5185279", "Q191067"]
        /// Who reads books aloud for a living: actors, on stage, on screen or by their voice.
        static let voices: Set<String> = ["Q33999", "Q2405480", "Q10800557", "Q2259451", "Q10798782"]
    }

    /// Titles are compared in these, on top of the language of the screen.
    static let titleLanguages = ["en", "fr", "de", "es", "it"]

    /// What the authors wrote, the best known first: names, years, kinds, and the characters in them.
    static func works(of authors: [String], language: String) -> String {
        """
        SELECT ?author ?item ?links ?key ?value WHERE {
          { SELECT DISTINCT ?author ?item ?links WHERE {
              VALUES ?author { \(list(authors)) }
              ?item wdt:P50 ?author ; wikibase:sitelinks ?links .
              FILTER NOT EXISTS { ?item wdt:P31 wd:\(Kind.edition) }
              FILTER NOT EXISTS { ?item wdt:P31 wd:\(Kind.article) }
            } ORDER BY DESC(?links) LIMIT 300 }
          { ?item rdfs:label ?value . \(filter(titleLanguages + [language])) BIND("label" AS ?key) }
          UNION { ?item skos:altLabel ?value . \(filter(titleLanguages + [language])) BIND("alias" AS ?key) }
          UNION { ?item wdt:P1476 ?value . BIND("original" AS ?key) }
          UNION { ?item wdt:P577 ?value . BIND("date" AS ?key) }
          UNION { ?item wdt:P31 ?value . BIND("kind" AS ?key) }
          UNION { ?item wdt:P674 ?value . BIND("character" AS ?key) }
        }
        """
    }

    /// Who or what these are, and the characters of `book`: names, dates, articles.
    static func things(_ ids: [String], charactersOf book: String?, language: String) -> String {
        let characters = book.map { """
            UNION
            { SELECT ?item ?links ("yes" AS ?isCharacter) WHERE {
                VALUES ?book { \(list([$0])) }
                ?book wdt:P674 ?item . ?item wikibase:sitelinks ?links .
              } ORDER BY DESC(?links) LIMIT 20 }
            """ } ?? ""
        return """
        SELECT ?item ?isCharacter ?links ?key ?value WHERE {
          { SELECT DISTINCT ?item ?links ?isCharacter WHERE {
              { VALUES ?item { \(list(ids)) } ?item wikibase:sitelinks ?links . }
              \(characters)
            } }
          { ?item rdfs:label ?value . \(filter([language, "en"])) BIND("label" AS ?key) }
          UNION { ?item schema:description ?value . \(filter([language])) BIND("about" AS ?key) }
          UNION { ?item wdt:P569 ?value . BIND("born" AS ?key) }
          UNION { ?item wdt:P570 ?value . BIND("died" AS ?key) }
          UNION { ?item wdt:P31 ?value . BIND("kind" AS ?key) }
          UNION { ?item wdt:P106 ?value . BIND("occupation" AS ?key) }
          UNION { ?item wdt:P170 ?maker . ?maker rdfs:label ?value . \(filter([language, "en"])) BIND("creator" AS ?key) }
          UNION { ?page schema:about ?item ; schema:name ?value ; schema:isPartOf ?site . BIND("article" AS ?key)
                  VALUES ?site { \(sites([language, "en"])) } }
        }
        """
    }

    /// The films and series the characters are in, the best known first, and who plays them.
    static func roles(of characters: [String], language: String) -> String {
        """
        SELECT ?character ?item ?links ?key ?value WHERE {
          { SELECT DISTINCT ?character ?item ?links WHERE {
              VALUES ?character { \(list(characters)) }
              { ?item p:P161 ?part . ?part pq:P453 ?character . }
              UNION { ?item wdt:P674 ?character ; wdt:P31/wdt:P279* wd:\(Kind.audiovisual) . }
              ?item wikibase:sitelinks ?links .
            } ORDER BY DESC(?links) LIMIT 60 }
          { ?item rdfs:label ?value . \(filter([language, "en"])) BIND("label" AS ?key) }
          UNION { ?item wdt:P577 ?value . BIND("date" AS ?key) }
          UNION { ?item wdt:P580 ?value . BIND("date" AS ?key) }
          UNION { ?item wdt:P31 ?value . BIND("kind" AS ?key) }
          UNION { ?item p:P161 ?cast . ?cast ps:P161 ?actor ; pq:P453 ?character . ?actor rdfs:label ?value .
                  \(filter([language, "en"])) BIND("actor" AS ?key) }
        }
        """
    }

    private static func list(_ ids: [String]) -> String {
        // Nothing but a number gets into a query, wherever it came from.
        ids.filter { $0.wholeMatch(of: /Q\d+/) != nil }.map { "wd:\($0)" }.joined(separator: " ")
    }

    /// "mul" is Wikidata's name for one that is the same in every language.
    private static func filter(_ languages: [String]) -> String {
        "FILTER(LANG(?value) IN (\(unique(languages + ["mul"]).map { "\"\($0)\"" }.joined(separator: ", "))))"
    }

    private static func sites(_ languages: [String]) -> String {
        unique(languages).map { "<https://\($0).wikipedia.org/>" }.joined(separator: " ")
    }

    private static func unique(_ languages: [String]) -> [String] {
        languages.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}
