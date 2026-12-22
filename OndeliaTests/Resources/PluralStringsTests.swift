import Foundation
import Testing
@testable import Isora

/// Counts read as language: "1 chapter", never "1 chapters".
struct PluralStringsTests {
    private func string(_ key: String, language: String, _ arguments: CVarArg...) throws -> String {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return String(format: format, locale: Locale(identifier: language), arguments: arguments)
    }

    @Test("One count", arguments: [
        ("en", 1, "1 chapter"), ("en", 2, "2 chapters"),
        ("fr", 1, "1 chapitre"), ("fr", 2, "2 chapitres"),
    ])
    func chapters(language: String, count: Int, expected: String) throws {
        #expect(try string("%d chapters", language: language, count) == expected)
    }

    @Test("Two counts in one text each take their own form")
    func twoCounts() throws {
        #expect(try string("%d books · %d results", language: "en", 1, 2) == "1 book · 2 results")
        #expect(try string("%d books · %d results", language: "en", 12, 1) == "12 books · 1 result")
        #expect(try string("%d books · %d results", language: "fr", 12, 1) == "12 livres · 1 résultat")
    }

    @Test("A count followed by a text")
    func countAndText() throws {
        let english = try string("Best streak: %d days. %@ of this month's goal.", language: "en", 1, "40%")
        #expect(english == "Best streak: 1 day. 40% of this month's goal.")
    }
}
