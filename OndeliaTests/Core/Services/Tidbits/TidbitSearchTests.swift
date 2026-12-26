import Foundation
@testable import Isora
import Synchronization
import Testing

@Suite("Tidbits: what ChatGPT finds on the web")
struct TidbitSearchTests {
    private let query = TidbitQuery(
        titles: ["Projet Dernière Chance"], authors: ["Andy Weir"], narrators: ["Emma Voix", "Paul Double", "Une Troisième"],
        others: ["Seul sur Mars"], language: "fr"
    )
    private static let pages = ["https://www.example.com/entretien/?utm_source=openai", "https://voix.example.org/emma?page=2"]
        .compactMap(URL.init)

    private func found(_ json: String, on tidbits: Tidbits = Tidbits(), for query: TidbitQuery? = nil) async throws -> Tidbits {
        try await TidbitSearch(language: "French") { _ in .init(text: json, pages: Self.pages) }.add(to: tidbits, for: query ?? self.query)
    }

    private func line(_ text: String, _ url: String = "https://example.com/entretien") -> String {
        #"{"text": "\#(text)", "url": "\#(url)"}"#
    }

    @Test("It searches, and is told the names and what was told already, and nothing else")
    func question() async throws {
        let asked = Mutex<ChatGPTAPI.Question?>(nil)
        let search = TidbitSearch(language: "French") { question in
            asked.withLock { $0 = question }
            return .init(text: "{}")
        }
        let known = Tidbits(lines: [.init(text: "Déjà dit.", source: .article(.init(language: "fr", title: "Livre")))])
        let tidbits = try await search.add(to: known, for: query)
        #expect(tidbits.lines == known.lines)
        #expect(tidbits.isSearched)

        let question = try #require(asked.withLock { $0 })
        #expect(question.searches)
        #expect(question.instructions.contains("in French"))
        #expect(question.messages == [.init(role: .user, text: """
            Title: Projet Dernière Chance
            Author: Andy Weir
            Read by: Emma Voix, Paul Double
            Already told, so find something else:
            - Déjà dit.
            """)])
        let schema = try #require(question.schema)
        #expect(throws: Never.self) { try JSONSerialization.jsonObject(with: Data(schema.json.utf8)) }
    }

    @Test("What is on none of the pages it opened is not told")
    func sources() async throws {
        let tidbits = try await found("""
            Here it is:
            {"book": [\(line("Andy Weir a calculé chaque orbite du roman lui-même.")),
                      \(line("Le roman s'est d'abord appelé autrement, dit-on.", "https://example.com/invente")),
                      \(line("Le livre a été écrit en trois semaines, dit-on.", "")),
                      \(line("Trop court."))]}
            """)
        #expect(tidbits.lines.map(\.text) == ["Andy Weir a calculé chaque orbite du roman lui-même."])
        #expect(tidbits.lines.first?.source.url?.absoluteString == "https://example.com/entretien")
        #expect(tidbits.lines.first?.isFromWikipedia == false)
        #expect(tidbits.author == nil)
    }

    @Test("A narrator comes with who they are and what else they read, from a page that says so")
    func narrators() async throws {
        let tidbits = try await found("""
            {"narrators": [
              {"name": "Emma VOIX", "about": "comédienne française", "lines": [], "url": "https://voix.example.org/emma?page=2",
               "books": [{"title": "Dune", "author": "Frank Herbert"}, {"title": "Dune", "author": "Frank Herbert"},
                         {"title": "Projet dernière chance", "author": "Andy Weir"}, {"title": "Emma", "author": ""}]},
              {"name": "Paul Double", "about": "Acteur", "lines": [], "url": "https://example.net/", "books": [{"title": "Emma", "author": ""}]},
              {"name": "Quelqu'un d'autre", "about": "Acteur", "lines": [], "url": "https://example.com/entretien", "books": []}
            ]}
            """)
        // Of Paul Double there is nothing a page says, and nobody asked about the other one.
        #expect(tidbits.narrators.map(\.name) == ["Emma Voix"])
        let emma = try #require(tidbits.narrators.first)
        #expect(emma.about == "Comédienne française")
        #expect(emma.works.map(\.title) == ["Dune", "Emma"])
        #expect(emma.works.map(\.author) == ["Frank Herbert", nil])
        #expect(emma.page?.host() == "voix.example.org")
        #expect(tidbits.author == nil)
    }

    @Test("What Wikipedia says stays, and is not said twice")
    func known() async throws {
        let article = Tidbits.Source.article(.init(language: "fr", title: "Andy Weir"))
        let known = Tidbits(
            lines: [.init(text: "Andy Weir a calculé chaque orbite du roman lui-même.", source: article)],
            author: .init(id: "Q1", name: "Andy Weir", about: "Écrivain américain", lines: [.init(text: "Il était programmeur.", source: article)]),
            works: [.init(id: "Q2", title: "Seul sur Mars")]
        )
        let answer = """
            {"book": [\(line("Andy Weir a calculé chaque orbite du roman, lui-même !")), \(line("Le roman est né de deux histoires abandonnées."))],
             "author": {"name": "Andy Weir", "about": "Auteur", "lines": [\(line("Il a longtemps publié sur son propre site."))],
                        "books": [{"title": "Artémis", "author": "Andy Weir"}], "url": "https://example.com/entretien"}}
            """
        let tidbits = try await found(answer, on: known)
        #expect(tidbits.lines.map(\.isFromWikipedia) == [true, false])
        #expect(tidbits.author == known.author)
        #expect(tidbits.works == known.works)

        // Nobody wrote an article about them.
        let new = try await found(answer)
        #expect(new.author?.about == "Auteur")
        #expect(new.author?.lines.count == 1)
        #expect(new.works.map(\.title) == ["Artémis"])
        #expect(new.author?.page != nil)

        // With two authors, it may have looked up the other one.
        var both = query
        both.authors = ["Quelqu'un", "Andy Weir"]
        let other = Tidbits(author: .init(id: "Q3", name: "Quelqu'un"))
        #expect(try await found(answer, on: other, for: both).author == other.author)
    }

    @Test("Turned down, it is not asked again; busy, it is")
    func failures() async throws {
        let refused = TidbitSearch(language: "French") { _ in throw ChatGPTFailure.refused }
        #expect(try await refused.add(to: Tidbits(), for: query).isSearched)
        await #expect(throws: ChatGPTFailure.busy) {
            try await TidbitSearch(language: "French") { _ in throw ChatGPTFailure.busy }.add(to: Tidbits(), for: query)
        }
        #expect(try await found("Je n'ai rien trouvé.") == Tidbits(isSearched: true))
    }

    @Test("The same page under two addresses", arguments: [
        ("https://www.example.com/a/", "https://example.com/a", true), ("https://example.com/a?utm_source=openai#b", "https://example.com/a", true),
        ("https://example.com/a?id=1", "https://example.com/a?id=2", false), ("https://example.com/a", "https://example.org/a", false)
    ])
    func addresses(first: String, second: String, isSame: Bool) throws {
        let keys = try [first, second].map { TidbitSearch.key(try #require(URL(string: $0))) }
        #expect((keys[0] == keys[1]) == isSame)
    }

    @Test("What points at a page is taken out of the text", arguments: [
        "Il lit ses livres debout. ([example.com](https://example.com/a?utm_source=openai))", "Il lit ses livres debout.【4†source】",
        "Il lit ses livres debout. \u{E200}cite\u{E202}turn0search1\u{E201}", "**Il lit ses livres debout.**"
    ])
    func marks(text: String) {
        #expect(TidbitSearch.clean(text) == "Il lit ses livres debout.")
    }
}
