import Foundation
@testable import Isora
import Testing

@Suite("Tidbits: reading an article")
struct TidbitMindTests {
    private let article = Tidbits.Article(language: "fr", title: "Vingt Mille Lieues sous les mers")

    private func pick(_ text: String, from sentence: String, known: [String] = [], isTranslated: Bool = false) -> Bool {
        TidbitPick(numbers: [1], text: text).holds(to: [sentence], known: known, isTranslated: isTranslated)
    }

    @Test("A line of Wikipedia says that it was reworded or translated, and the page of a site only its name")
    func origins() throws {
        let origins = [nil, Tidbits.Writer.device, .chatGPT].map {
            Tidbits.Line(text: "", source: .article(article), translator: $0).origin
        }
        // Whoever did it.
        #expect(Set(origins).count == 2)
        #expect(!origins.contains(Tidbits.Source.article(article).name))
        let page = Tidbits.Source.page(try #require(URL(string: "https://www.audible.com/a")))
        #expect(page.name == "audible.com")
        #expect(Tidbits.Line(text: "", source: page).origin == page.name)
    }

    // MARK: - The article

    @Test("What tells the story and what lists references are told apart from the rest", arguments: [
        ([], WikiArticle.Part.lead), (["Résumé"], .story), (["Résumé", "Origine"], .story), (["Plot summary"], .story),
        (["Histoire"], .story), (["Histoire du texte"], .other), (["Genèse"], .making), (["Background", "Title"], .making),
        (["References"], .apparatus), (["Notes et références"], .apparatus), (["Réception"], .other)
    ] as [([String], WikiArticle.Part)])
    func parts(path: [String], part: WikiArticle.Part) {
        #expect(WikiArticle.part(of: path) == part)
    }

    @Test("The life of a character is the story, and that of an author is not", arguments: [
        (["Biographie"], .story, .other), (["Family"], .story, .other), (["Création du personnage"], .making, .story),
        (["Références"], .apparatus, .apparatus)
    ] as [([String], WikiArticle.Part, WikiArticle.Part)])
    func lives(path: [String], ofCharacter: WikiArticle.Part, ofAuthor: WikiArticle.Part) {
        #expect(WikiArticle.part(of: path, isCharacter: true) == ofCharacter)
        #expect(WikiArticle.part(of: path, isCharacter: false) == ofAuthor)
    }

    @Test("A heading holds until one of its level")
    func headings() {
        let sentence = "Une phrase assez longue pour être racontée à quelqu'un."
        let article = WikiArticle("\(sentence)\n== Résumé ==\n=== Fin ===\n\(sentence)\n== Genèse ==\n\(sentence)")
        #expect(article.sections.map(\.path) == [[], ["Résumé", "Fin"], ["Genèse"]])
        #expect(article.aroundTheBook.count == 2)
    }

    @Test("Captions and entries of lists are not sentences")
    func fragments() {
        #expect(WikiArticle("""
            Le Nautilus.
            Jean-Paul Dekiss, Jules Verne l'enchanteur, éditions du Félin, Paris, 1999
            Les Fiancés de l'hiver, Gallimard Jeunesse, 2013, 528 p.
            1961 : L'Île mystérieuse, film de Cy Endfield avec Herbert Lom.
            """).sections.isEmpty)
    }

    @Test("A sentence that names the book comes with the next one")
    func mentions() {
        let article = WikiArticle("""
            Il achète un bateau à voile qu'il appelle le Saint-Michel.
            Il écrit Vingt mille lieues sous les mers à son bord, au Crotoy.
            Son éditeur et lui en discutent longuement par lettres.
            Il est ensuite élu au conseil municipal de la ville d'Amiens.
            """)
        #expect(article.mentioning(["Vingt Mille Lieues sous les mers"]).count == 2)
        #expect(article.mentioning(["L"]).isEmpty)
    }

    @Test("What a character's life says of their name is left for the end")
    func names() {
        let article = WikiArticle("""
            Jean Valjean est le personnage principal du roman Les Misérables, de Victor Hugo.
            == Biographie ==
            Un autre homme est arrêté sous le nom de Jean Valjean, et son origine le trahit.
            == Création ==
            Victor Hugo a tiré son nom de « voilà Jean », dont il est la contraction en latin.
            """, isCharacter: true)
        #expect(article.aboutTheName == ["Victor Hugo a tiré son nom de « voilà Jean », dont il est la contraction en latin."])
    }

    // MARK: - What a model wrote

    @Test("The lines of an answer, whatever is around them")
    func answers() {
        let picks = TidbitPick.all(in: """
            Here are the lines:
            4, 5 | The Nautilus had its name before the novel.
            - [7] | **George Sand** gave him the idea.
            Something else.
            NONE
            """)
        #expect(picks == [
            TidbitPick(numbers: [4, 5], text: "The Nautilus had its name before the novel."),
            TidbitPick(numbers: [7], text: "George Sand gave him the idea.")
        ])
    }

    @Test("A figure is not cut at the end of a line")
    func figures() {
        let picks = TidbitPick.all(in: "4 | Environ 80 000 km, ou 1 080 000 pas, en 1870.")
        #expect(picks.map(\.text) == ["Environ 80\u{202F}000 km, ou 1\u{202F}080\u{202F}000 pas, en 1870."])
    }

    @Test("What is not in the article does not pass")
    func invented() {
        let sentence = "Le Nautilus reprend le nom du sous-marin de Robert Fulton, mis au point en 1797."
        #expect(pick("Le Nautilus tient son nom du sous-marin de Robert Fulton.", from: sentence))
        #expect(pick("Mis au point en 1797, un sous-marin de Fulton s'appelle Nautilus.", from: sentence))
        // Another year, someone else, and something else altogether.
        #expect(!pick("Le Nautilus tient son nom d'un sous-marin mis au point en 1800.", from: sentence))
        #expect(!pick("Le Nautilus reprend le nom du sous-marin de Robert Fulton et de Napoléon.", from: sentence))
        #expect(!pick("Ce roman reste parmi les plus traduits dans toute la littérature française.", from: sentence))
    }

    @Test("The book and its author may be named where the article says \"he\"")
    func known() {
        let sentence = "Il voulait en faire un aristocrate polonais, ce que son éditeur a refusé."
        let text = "L'éditeur de Jules Verne a refusé un aristocrate polonais."
        #expect(!pick(text, from: sentence))
        #expect(pick(text, from: sentence, known: ["Jules Verne"]))
    }

    @Test("Translated, the numbers still have to be there")
    func translated() {
        let sentence = "The book covers about 80,000 kilometres, and was published in 1870."
        #expect(pick("Le voyage fait environ 80 000 km, et le livre paraît en 1870.", from: sentence, isTranslated: true))
        #expect(!pick("Le voyage fait environ 90 000 km, et le livre paraît en 1870.", from: sentence, isTranslated: true))
    }

    @Test("Each sentence is told once, and only as many as asked for")
    func lines() async throws {
        let sentences = (1...12).map { "La phrase numéro \($0) dit quelque chose de vrai sur ce livre." }
        let mind = TidbitMind(writer: .chatGPT, room: 40_000, rounds: 1, language: "French") { instructions, prompt in
            #expect(instructions.contains("NONE"))
            #expect(prompt.contains("[12] La phrase"))
            return (["1 | \(sentences[0])", "99 | \(sentences[0])"] + sentences.enumerated().map { "\($0 + 1) | \($1)" }).joined(separator: "\n")
        }
        let lines = try await mind.lines(on: .book("Livre"), in: sentences, of: article, screen: "fr", known: [])
        #expect(lines.map(\.text) == Array(sentences.prefix(6)))
        #expect(lines.allSatisfy { $0.translator == nil })
    }

    @Test("ChatGPT that turns an article down has nothing to say; busy, it is asked again another time")
    func chatGPT() async throws {
        let refusing = TidbitMind.chatGPT(language: "French") { _ in throw ChatGPTFailure.refused }
        let sentences = ["Une phrase assez longue pour être racontée à quelqu'un."]
        #expect(try await refusing.lines(on: .name(of: "Nemo"), in: sentences, of: article, screen: "fr", known: []).isEmpty)

        let busy = TidbitMind.chatGPT(language: "French") { _ in throw ChatGPTFailure.busy }
        await #expect(throws: TidbitMind.Later.self) {
            try await busy.lines(on: .name(of: "Nemo"), in: sentences, of: article, screen: "fr", known: [])
        }
    }

    @Test("An article's address")
    func address() {
        #expect(Tidbits.Article(language: "fr", title: "Capitaine Nemo").url?.absoluteString == "https://fr.wikipedia.org/wiki/Capitaine_Nemo")
        #expect(Tidbits.Article(language: "fr", title: "Qui ?").url?.absoluteString == "https://fr.wikipedia.org/wiki/Qui_%3F")
    }
}
