import Foundation
import LibraryModels
import Testing
@testable import Isora

@Suite("Hardcover matches")
struct HardcoverMatchTests {
    private func match(_ title: String, by author: String, lengths: [Int] = [], id: Int = 1) -> HardcoverMatch {
        HardcoverMatch(
            HardcoverAPI.SearchHit(id: id, title: title, authorNames: [author], image: nil),
            title: "Le Petit Prince", author: "Antoine de Saint-Exupéry", duration: 7_080, lengths: lengths
        )
    }

    @Test("Titles and authors match whatever their case, accents and punctuation")
    func foldsNames() {
        let same = match("le petit-prince", by: "Antoine de Saint Exupery")
        #expect(same.sameTitle)
        #expect(same.sameAuthor)
        #expect(!match("Le Petit Prince 2", by: "Someone Else").sameTitle)
    }

    @Test("A length matches within a minute or a hundredth, whichever is more")
    func comparesLengths() {
        #expect(match("X", by: "Y", lengths: [20_000, 7_130]).sameLength)
        #expect(!match("X", by: "Y", lengths: [7_400]).sameLength)
        #expect(!match("X", by: "Y").sameLength)
    }

    @Test("Nothing in common gives no reason")
    func reason() {
        #expect(match("X", by: "Y").reason == nil)
        #expect(match("Le Petit Prince", by: "Y").reason != nil)
    }

    @Test("Results of the same length come first, the others keep their order")
    func ranks() {
        let ranked = HardcoverMatch.ranked([
            match("A", by: "Y", id: 1), match("B", by: "Y", id: 2), match("C", by: "Y", lengths: [7_080], id: 3)
        ])
        #expect(ranked.map(\.id) == [3, 1, 2])
    }

    @Test("Only a book's address on Hardcover is read as a link", arguments: [
        ("https://hardcover.app/books/the-final-empire", "the-final-empire"),
        (" https://hardcover.app/books/the-final-empire/editions?x=1 ", "the-final-empire"),
        ("https://example.com/books/the-final-empire", nil),
        ("https://hardcover.app/books", nil),
        ("The Final Empire, Brandon Sanderson", nil)
    ] as [(String, String?)])
    func slugs(text: String, slug: String?) {
        #expect(HardcoverAPI.bookSlug(in: text) == slug)
    }

    @Test("Narrators in one string are told apart")
    func narrators() {
        #expect(AudiobookModel.names(in: "Jeff Hays, Travis Baldree & Annie Ellicott") == ["Jeff Hays", "Travis Baldree", "Annie Ellicott"])
        #expect(AudiobookModel.names(in: " ").isEmpty)
    }

    @MainActor
    @Test("An audiobook waved away stays so, and keeps those another device added")
    func declined() throws {
        let suite = "HardcoverMatchTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let book = AudiobookModel(title: "A", author: "B")
        let declined = HardcoverDeclined(defaults: defaults)
        defaults.set(["elsewhere"], forKey: HardcoverDeclined.key)
        #expect(!declined.contains(book))
        declined.add(book)
        #expect(HardcoverDeclined(defaults: defaults).contains(book))
        #expect(defaults.stringArray(forKey: HardcoverDeclined.key)?.contains("elsewhere") == true)
    }
}
