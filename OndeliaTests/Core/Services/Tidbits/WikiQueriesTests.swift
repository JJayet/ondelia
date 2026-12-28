import Foundation
@testable import Isora
import Testing

@Suite("Tidbits: what Wikidata is asked")
struct WikiQueriesTests {
    private static let lists = [WikiQueries.works(of: ["Q33977"]), WikiQueries.characters(of: "Q183565"), WikiQueries.roles(of: ["Q207189"])]

    private static func details(of ids: [String]) -> [String] {
        [
            WikiQueries.facts(ofWorks: ids, language: "fr"), WikiQueries.facts(ofThings: ids, language: "fr"),
            WikiQueries.facts(ofRoles: ids, characters: ["Q207189", "Q800"], language: "fr")
        ]
    }

    /// Wikidata takes a minute to do both at once, and gives up. Made-up answers would not show it.
    @Test("A question asks which things there are, or what is known of them, and never both")
    func apart() {
        for query in Self.lists {
            #expect(query.contains("ORDER BY") && query.contains("LIMIT"))
            #expect(!query.contains("rdfs:label"))
        }
        for query in Self.details(of: ["Q1", "Q2"]) {
            #expect(query.contains("rdfs:label"))
            #expect(!query.contains("ORDER BY"))
        }
        // In an arm of a UNION, a VALUES is as slow.
        for query in Self.lists + Self.details(of: ["Q1", "Q2"]) {
            #expect(query.components(separatedBy: "VALUES").count == 2)
        }
    }

    @Test("As many things as are asked about at once fit in an address")
    func length() throws {
        for query in Self.details(of: (0..<WikiQueries.atOnce).map { "Q\(100_000_000 + $0)" }) {
            let encoded = try #require(query.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
            // What the server says no to, in all.
            #expect(encoded.count < 8_000)
        }
    }

    @Test("Nothing but a number gets into a question")
    func numbers() {
        #expect(!WikiQueries.works(of: ["Q1", "Q2 } DROP", "\" ."]).contains("DROP"))
    }
}
