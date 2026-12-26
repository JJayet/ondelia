import Foundation
@testable import Isora
import Testing

extension WikimediaTests {
    @Suite("Tidbits: finding them")
    struct TidbitFinderTests {
        /// Everything reported on the way.
        @MainActor
        private final class Reports {
            var all: [Tidbits] = []
        }

        private let servers = FakeWikimedia.hosts.map { host in
            StubServer(host: host) { request in
                request.url.flatMap(FakeWikimedia.answer).map { .init(body: $0) } ?? .init(status: 404)
            }
        }

        /// Takes every sentence as it is, after one that is in none of them.
        private static let copyist = TidbitMind(writer: .device, room: 4_500, rounds: 3, language: "French") { _, prompt in
            let lines = prompt.components(separatedBy: "\n").compactMap { line in
                line.wholeMatch(of: /\[(\d+)\] (.+)/).map { "\($0.output.1) | \($0.output.2)" }
            }
            return (["1 | Ce roman s'est vendu à 5000 exemplaires en une semaine."] + lines).joined(separator: "\n")
        }

        private func query(_ title: String, narrators: [String] = [], others: [String] = [], language: String = "fr") -> TidbitQuery {
            TidbitQuery(titles: [title], authors: ["Jules Verne"], narrators: narrators, others: others, language: language)
        }

        @MainActor
        private func find(_ query: TidbitQuery, mind: TidbitMind? = nil, reports: Reports? = nil) async throws -> Tidbits {
            let server = try #require(servers.first)
            return try await server.run { try await TidbitFinder(query: query, mind: mind).find { reports?.all.append($0) } }
        }

        @Test("A book is found under a tome number, with its author, a character and what is told of them")
        @MainActor
        func everything() async throws {
            let reports = Reports()
            let tidbits = try await find(query("Vingt mille lieues sous les mers (Tome 1)"), mind: Self.copyist, reports: reports)

            #expect(tidbits.isWritten)
            // From the genesis first, never from the plot, and not what nobody wrote.
            #expect(tidbits.lines.first?.text == "L'idée du roman vient aussi de George Sand, qui écrit à Jules Verne en juillet 1865.")
            #expect(!tidbits.lines.contains { $0.text.contains("Aronnax") || $0.text.contains("5000") })
            #expect(tidbits.lines.allSatisfy { $0.translator == nil })

            let author = try #require(tidbits.author)
            #expect(author.about == "Écrivain français")
            #expect(author.born == 1828)
            #expect(author.died == 1905)
            #expect(author.lines.first?.text.contains("Saint-Michel") == true)
            // Neither the series nor the short story, nor a book twice, nor what the other Jules Verne wrote.
            #expect(tidbits.works.map(\.year) == [1872, 1875])

            // The names came first, for the page not to wait for the reading.
            #expect(reports.all.first?.author != nil)
            #expect(reports.all.first?.lines.isEmpty == true)
        }

        @Test("A character needs an article, and is on screen since the first film known")
        @MainActor
        func character() async throws {
            let tidbits = try await find(query("20,000 Leagues Under the Sea"), mind: Self.copyist)

            #expect(tidbits.characters.map(\.name) == ["Capitaine Nemo"])
            let nemo = try #require(tidbits.characters.first)
            #expect(nemo.creator == "Jules Verne")
            #expect(nemo.onScreenSince == 1916)
            #expect(nemo.roles.map(\.year) == [1954, 2003, 2024])
            #expect(nemo.roles.map(\.kind) == [.film, .film, .series])
            #expect(nemo.roles.last?.actor == "Shazad Latif")
            #expect(nemo.returns.map(\.title) == ["L’Île mystérieuse"])
            #expect(nemo.nameLines.first?.text.contains("latin") == true)
            #expect(nemo.past.contains { $0.text.contains("Hetzel") })
            #expect(nemo.hasSecrets)
        }

        @Test("Of two people with the narrator's name, the one who reads aloud; of two who do, neither")
        @MainActor
        func narrators() async throws {
            let tidbits = try await find(query("Vingt mille lieues sous les mers", narrators: ["Emma Voix", "Paul Double"]), mind: Self.copyist)

            #expect(tidbits.narrators.map(\.id) == ["Q700"])
            #expect(tidbits.narrators.first?.about == "Comédienne française")
            #expect(tidbits.narrators.first?.lines.count == 1)
        }

        @Test("Someone who reads books for a living comes before an actor of that name")
        @MainActor
        func narratorByTrade() async throws {
            let tidbits = try await find(query("Vingt mille lieues sous les mers", narrators: ["Rose Lit"]))
            #expect(tidbits.narrators.map(\.id) == ["Q721"])
        }

        @Test("Without anyone to read the articles, the names are there and the rest is still to come")
        @MainActor
        func nobodyReads() async throws {
            let tidbits = try await find(query("Vingt mille lieues sous les mers"))

            #expect(tidbits.author != nil)
            #expect(tidbits.characters.count == 1)
            #expect(tidbits.lines.isEmpty)
            #expect(!tidbits.isWritten)
            #expect(!servers.contains { $0.url.host() == "fr.wikipedia.org" && !$0.requests.isEmpty })
        }

        @Test("A book its author is not known for gives nothing, unless another of theirs says who they are")
        @MainActor
        func doubt() async throws {
            #expect(try await find(query("Autre chose")).isEmpty)

            let tidbits = try await find(query("Autre chose", others: ["The Mysterious Island"]))
            #expect(tidbits.author?.id == "Q33977")
            #expect(tidbits.characters.isEmpty)

            // The listener's other audiobooks are compared here: nobody is told of them.
            #expect(!servers.flatMap(\.requests).contains { $0.url?.absoluteString.contains("Mysterious") == true })
        }

        @Test("Only names are sent, by an app that says which one it is")
        @MainActor
        func requests() async throws {
            _ = try await find(query("Vingt mille lieues sous les mers"))

            let requests = servers.flatMap(\.requests)
            #expect(!requests.isEmpty)
            #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "User-Agent")?.hasPrefix("Ondelia/") == true })
            #expect(requests.allSatisfy { $0.httpMethod == "GET" && $0.url?.scheme == "https" })
        }

        @Test("A line from an English article says who translated it")
        @MainActor
        func translated() async throws {
            let tidbits = try await find(query("Vingt mille lieues sous les mers", language: "de"), mind: Self.copyist)

            let nemo = try #require(tidbits.characters.first)
            #expect(nemo.article.language == "en")
            #expect(nemo.past.first?.translator == .device)
        }

        // MARK: - Titles

        private func work(_ id: String, _ name: String, links: Int = 10) -> [WikiThing] {
            WikiThing.all(
                on: [WikiAPI.Fact(row: ["author": "Q1", "item": id, "links": "\(links)"], language: nil)], of: "author",
                knowing: [WikiAPI.Fact(row: ["item": id, "key": "label", "value": name], language: "en")]
            )
        }

        @Test("The series may come first in a title", arguments: [
            "Mistborn: The Final Empire", "Mistborn - The Final Empire", "The Final Empire - Mistborn", "The Final Empire (Mistborn, Book 1)"
        ])
        func seriesFirst(title: String) {
            let catalogue = TidbitFinder.catalogue(in: work("Q2", "The Final Empire"), titles: [title], others: [])
            #expect(catalogue?.book?.id == "Q2")
        }

        @Test("When both halves of a title are books, there is no telling which one it is")
        func bothHalves() {
            let works = work("Q2", "Red Rising") + work("Q3", "Golden Son")
            #expect(TidbitFinder.catalogue(in: works, titles: ["Red Rising - Golden Son"], others: []) == nil)
            // A colon goes one way only.
            #expect(TidbitFinder.catalogue(in: works, titles: ["Red Rising: Golden Son"], others: [])?.book?.id == "Q3")
        }

        @Test("Names are the same with and without spaces after their dots, and last names may come first")
        func names() {
            #expect(TidbitFinder.isSame("J.R.R. Tolkien", "J. R. R. Tolkien"))
            #expect(!TidbitFinder.isSame("Emma Voix", "Emma Voixier"))
            #expect(TidbitQuery.authors(in: "Verne, Jules") == ["Jules Verne"])
            #expect(TidbitQuery.authors(in: "Neil Gaiman, Terry Pratchett") == ["Neil Gaiman", "Terry Pratchett"])
            #expect(TidbitQuery.authors(in: "Jules Verne") == ["Jules Verne"])
        }
    }
}
