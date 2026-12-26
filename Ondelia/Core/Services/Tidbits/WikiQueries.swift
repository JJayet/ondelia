import Foundation

/// The questions asked of Wikidata, in SPARQL. They hold nothing but its own numbers and languages.
///
/// Each comes in two: which things, then what is known of them, as a list of facts whose `key` says what
/// `value` is. Asked at once, Wikidata reads the names of everything it has before it looks at which are
/// wanted, and gives up after a minute. For the same reason only the first line of a question is a VALUES.
enum WikiQueries {
    /// Wikidata's numbers for the kinds of things told apart here.
    enum Kind {
        static let human = "Q5"
        static let edition = "Q3331189"
        static let article = "Q13442814"
        static let audiovisual = "Q2431196"
        static let miniseries = "Q1259759"
        /// Series: on television, animated, anime, on the web.
        static let shows: Set<String> = ["Q5398426", "Q581714", "Q63952888", "Q117467246", "Q526877"]
        /// A part of a series, or several films at once: an episode, a season, a film series, a trilogy, a duology.
        static let partsAndSets: Set<String> = ["Q21191270", "Q1983062", "Q61220733", "Q3464665", "Q24856", "Q13593818", "Q67655225"]
        /// What a book is: a literary, written or dramatic work, a book, a play, nonfiction, several volumes.
        static let books: Set<String> = [
            "Q7725634", "Q47461344", "Q116476516", "Q571", "Q25379", "Q20540385", "Q10432278", "Q8261", "Q149537", "Q1279564"
        ]
        /// Several books under one name: a series of books, of novels, a cycle, a trilogy and the like.
        static let bookSeries: Set<String> = [
            "Q277759", "Q1667921", "Q13593966", "Q47068459", "Q867335", "Q17710980", "Q2656974", "Q614101", "Q14406742",
            "Q7725310", "Q17489659", "Q17518870"
        ]
        /// Too short to be an audiobook by themselves: a short story, a novelette, a poem, a sonnet, an article,
        /// a chapter, a letter, a speech, a song, its words.
        static let shortWorks: Set<String> = [
            "Q49084", "Q472808", "Q5185279", "Q80056", "Q191067", "Q1980247", "Q133492", "Q861911", "Q7366", "Q602446"
        ]
        /// One translation, one audiobook, one printing of a book that is there already.
        static let editions: Set<String> = [edition, "Q21112633", "Q122731938", "Q57933693", "Q53731850"]
        /// A page that lists works is not one itself.
        static let lists: Set<String> = ["Q13406463", "Q26876682", "Q140132765", "Q1631107"]
        /// Who reads books aloud for a living, by name: audiobook narrators, and narrators of any kind.
        static let narrators: Set<String> = ["Q20856740", "Q755070"]
        /// Who often does: actors, on stage, on screen or by their voice.
        static let voices: Set<String> = ["Q33999", "Q2405480", "Q10800557", "Q2259451", "Q10798782"]
    }

    /// Titles are compared in these, on top of the language of the screen.
    static let titleLanguages = ["en", "fr", "de", "es", "it"]

    /// How many things to ask about in one go: a request cannot be longer than 8,000 characters.
    static let atOnce = 250

    // MARK: - Which things

    /// What the authors wrote, the best known first.
    static func works(of authors: [String]) -> String {
        """
        SELECT DISTINCT ?author ?item ?links WHERE {
          VALUES ?author { \(list(authors)) }
          ?item wdt:P50 ?author ; wikibase:sitelinks ?links .
          FILTER NOT EXISTS { ?item wdt:P31 wd:\(Kind.edition) }
          FILTER NOT EXISTS { ?item wdt:P31 wd:\(Kind.article) }
        } ORDER BY DESC(?links) LIMIT 500
        """
    }

    /// Who is in the book, the best known first.
    static func characters(of book: String) -> String {
        """
        SELECT DISTINCT ?item ?links WHERE {
          VALUES ?book { \(list([book])) }
          ?book wdt:P674 ?item .
          ?item wikibase:sitelinks ?links .
        } ORDER BY DESC(?links) LIMIT 20
        """
    }

    /// The films and series the characters are in, the best known first.
    static func roles(of characters: [String]) -> String {
        """
        SELECT DISTINCT ?character ?item ?links WHERE {
          VALUES ?character { \(list(characters)) }
          { ?item p:P161 ?part . ?part pq:P453 ?character . }
          UNION { ?item wdt:P674 ?character ; wdt:P31/wdt:P279* wd:\(Kind.audiovisual) . }
          ?item wikibase:sitelinks ?links .
        } ORDER BY DESC(?links) LIMIT 60
        """
    }

    // MARK: - What is known of them

    /// Names, years, kinds, and the characters in them. A short story is a "literary work" like a novel, and
    /// its form says which: both go by "kind" here.
    static func facts(ofWorks ids: [String], language: String) -> String {
        """
        SELECT ?item ?key ?value WHERE {
          VALUES ?item { \(list(ids)) }
          { ?item rdfs:label ?value . \(filter(titleLanguages + [language])) BIND("label" AS ?key) }
          UNION { ?item skos:altLabel ?value . \(filter(titleLanguages + [language])) BIND("alias" AS ?key) }
          UNION { ?item wdt:P1476 ?value . BIND("original" AS ?key) }
          UNION { ?item wdt:P577 ?value . BIND("date" AS ?key) }
          UNION { ?item wdt:P31 ?value . BIND("kind" AS ?key) }
          UNION { ?item wdt:P7937 ?value . BIND("kind" AS ?key) }
          UNION { ?item wdt:P674 ?value . BIND("character" AS ?key) }
        }
        """
    }

    /// Who or what these are: names, dates, articles.
    static func facts(ofThings ids: [String], language: String) -> String {
        """
        SELECT ?item ?key ?value WHERE {
          VALUES ?item { \(list(ids)) }
          { ?item rdfs:label ?value . \(filter([language, "en"])) BIND("label" AS ?key) }
          UNION { ?item schema:description ?value . \(filter([language])) BIND("about" AS ?key) }
          UNION { ?item wdt:P569 ?value . BIND("born" AS ?key) }
          UNION { ?item wdt:P570 ?value . BIND("died" AS ?key) }
          UNION { ?item wdt:P31 ?value . BIND("kind" AS ?key) }
          UNION { ?item wdt:P106 ?value . BIND("occupation" AS ?key) }
          UNION { ?item wdt:P170 ?maker . ?maker rdfs:label ?value . \(filter([language, "en"])) BIND("creator" AS ?key) }
          UNION { ?page schema:about ?item ; schema:isPartOf ?site ; schema:name ?value .
                  FILTER(?site IN (\(sites([language, "en"])))) BIND("article" AS ?key) }
        }
        """
    }

    /// What the films and series are called, their years, and who plays `characters` in them.
    static func facts(ofRoles ids: [String], characters: [String], language: String) -> String {
        """
        SELECT ?character ?item ?key ?value WHERE {
          VALUES ?item { \(list(ids)) }
          { ?item rdfs:label ?value . \(filter([language, "en"])) BIND("label" AS ?key) }
          UNION { ?item wdt:P577 ?value . BIND("date" AS ?key) }
          UNION { ?item wdt:P580 ?value . BIND("date" AS ?key) }
          UNION { ?item wdt:P31 ?value . BIND("kind" AS ?key) }
          UNION { ?item p:P161 ?cast . ?cast pq:P453 ?character ; ps:P161 ?actor . ?actor rdfs:label ?value .
                  FILTER(?character IN (\(list(characters, by: ", ")))) \(filter([language, "en"])) BIND("actor" AS ?key) }
        }
        """
    }

    // MARK: - Their parts

    private static func list(_ ids: [String], by separator: String = " ") -> String {
        // Nothing but a number gets into a query, wherever it came from.
        ids.filter { $0.wholeMatch(of: /Q\d+/) != nil }.map { "wd:\($0)" }.joined(separator: separator)
    }

    /// "mul" is Wikidata's name for one that is the same in every language.
    private static func filter(_ languages: [String]) -> String {
        "FILTER(LANG(?value) IN (\(unique(languages + ["mul"]).map { "\"\($0)\"" }.joined(separator: ", "))))"
    }

    private static func sites(_ languages: [String]) -> String {
        unique(languages).map { "<https://\($0).wikipedia.org/>" }.joined(separator: ", ")
    }

    private static func unique(_ languages: [String]) -> [String] {
        languages.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}
