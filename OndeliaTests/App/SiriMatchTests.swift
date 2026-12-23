import Foundation
import LibraryModels
import Testing
@testable import Isora

/// Which audiobook Siri's words name.
@MainActor
@Suite("Siri audiobook match")
struct SiriMatchTests {
    private let library = [
        "The Hobbit", "The Fellowship of the Ring", "It", "L’Étranger", "Ender's Game", "Dune Messiah", "Dune"
    ].map { AudiobookModel(title: $0, duration: 3600) }

    private func match(_ name: String) -> String? {
        PlaybackCommands.bestMatch(for: name, in: library)?.title
    }

    @Test("Case, accents and punctuation do not matter")
    func spokenForm() {
        #expect(match("the hobbit") == "The Hobbit")
        #expect(match("L'etranger") == "L’Étranger")
        #expect(match("enders game") == "Ender's Game")
    }

    @Test("The whole title wins over one that only starts with it")
    func exactFirst() {
        #expect(match("dune") == "Dune")
        #expect(match("dune messiah") == "Dune Messiah")
        #expect(match("fellowship of the ring") == "The Fellowship of the Ring")
    }

    @Test("Naming the author too still finds the title")
    func withAuthor() {
        #expect(match("The Hobbit by Tolkien") == "The Hobbit")
    }

    @Test("A name that is in no title finds nothing")
    func noMatch() {
        #expect(match("Project Hail Mary") == nil)
        // "It" is a word here, not the title.
        #expect(match("read it again") == nil)
        #expect(match("?!") == nil)
    }
}
