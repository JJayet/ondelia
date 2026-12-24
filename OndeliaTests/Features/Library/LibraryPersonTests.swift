import Foundation
import Testing
@testable import Isora

@Suite("Authors and narrators")
struct LibraryPersonTests {
    @Test("A shared credit splits into one name per person")
    func splitsSharedCredits() {
        #expect(LibraryPerson.names(in: "Peter Straub, Stephen King") == ["Peter Straub", "Stephen King"])
        #expect(LibraryPerson.names(in: "Neil Gaiman & Terry Pratchett") == ["Neil Gaiman", "Terry Pratchett"])
        #expect(LibraryPerson.names(in: "Stephen King") == ["Stephen King"])
        #expect(LibraryPerson.names(in: "").isEmpty)
    }

    @Test("Everyone a credit names is listed, with how many audiobooks are theirs")
    func listings() {
        let people = LibraryPerson.listings(.author, credits: [
            "Terry Pratchett", "Neil Gaiman, Terry Pratchett", "Émile Zola", "emile zola", ""
        ])
        #expect(people.map(\.person.name) == ["Émile Zola", "Neil Gaiman", "Terry Pratchett"])
        #expect(people.map(\.count) == [2, 1, 2])
        #expect(people.allSatisfy { $0.person.role == .author })
    }

    @Test("A credit that names someone twice counts once")
    func twice() {
        #expect(LibraryPerson.listings(.narrator, credits: ["Ann, ann; ANN"]).map(\.count) == [1])
    }

    @Test("A person matches their whole name in the right credit")
    func matches() {
        let king = LibraryPerson(role: .author, name: "Stephen King")
        #expect(king.matches(author: "Peter Straub, stephen king", narrator: nil))
        #expect(!king.matches(author: "Stephen Kingsley", narrator: "Stephen King"))
        #expect(!king.matches(author: nil, narrator: nil))
        #expect(LibraryPerson(role: .narrator, name: "Stephen King").matches(author: nil, narrator: "Stephen King"))
    }
}
