import Foundation
@testable import Isora
import Testing

@Suite("The plotlines of an audiobook")
struct PlotLedgerTests {
    private static let story: [PlotLedger.Note] = [
        (1, "Count Orlo is found dead, a glass in his hand. Mina suspects poison."),
        (2, "Mina meets Doctor Vance, who finds arsenic in the glass."),
        (3, "A letter threatens Mina. She hides it from her brother Tom."),
        (4, "Tom finds the letter and leaves for Trieste."),
        (5, "Vance confesses: he poisoned Orlo out of jealousy.")
    ]

    private func read(_ text: String, _ chapters: ClosedRange<Int>, into ledger: inout PlotLedger) {
        let notes = Self.story.filter { chapters.contains($0.number) }
        let told = Self.story.prefix { $0.number <= chapters.upperBound }.map(\.text).joined(separator: " ")
        ledger.read(text, of: notes, raw: notes.map(\.text), known: RecapText.words(in: told, from: 2))
    }

    /// Two plotlines after three chapters.
    private func begun() -> PlotLedger {
        var ledger = PlotLedger(language: "en")
        read("""
            Who poisoned Count Orlo? | 1 | Orlo is found dead, a glass in his hand | ?
            Who poisoned Count Orlo? | Chapter 2 | Doctor Vance finds arsenic in the glass. | ?
            - who threatens Mina? | 3 | A letter threatens Mina. | ?
            """, 1...3, into: &ledger)
        return ledger
    }

    @Test("A plotline comes up, moves, and is answered, each step at its chapter")
    func follows() {
        var ledger = begun()
        #expect(ledger.plotlines.map(\.title) == ["Who poisoned Count Orlo?", "Who threatens Mina?"])
        #expect(ledger.plotlines[0].steps.map(\.chapter) == [1, 2])
        #expect(ledger.plotlines[0].steps[0].text == "Orlo is found dead, a glass in his hand.")
        #expect(ledger.open.map(\.id) == [0, 1])
        read("""
            A | 5 | Vance confesses that he poisoned Orlo. | !
            B. Who threatens Mina? | 4 | Tom finds the letter. | ?
            Why does Tom leave? | 4 | Tom leaves for Trieste. | ?
            """, 4...5, into: &ledger)
        #expect(ledger.plotlines.map(\.isSettled) == [true, false, false])
        #expect(ledger.plotlines[1].steps.map(\.chapter) == [3, 4])
        #expect(ledger.open.map(\.title) == ["Who threatens Mina?", "Why does Tom leave?"])
        #expect(ledger.count == 5)
    }

    @Test("What no note says is left out: a name from later, a chapter that was not read, a step of its own making")
    func inventsNothing() {
        var ledger = PlotLedger(language: "en")
        read("""
            Who poisoned Count Orlo? | 1 | Orlo is found dead by Doctor Vance. | ?
            Who poisoned Count Orlo? | 1 | Orlo Was Found Dead By Doctor Vance. | ?
            Who poisoned Count Orlo? | 5 | Vance confesses. | !
            What does Baron Strahd want? | 1 | Mina suspects poison. | ?
            Who is the thief? | 1 | Jewels vanish during a masked ball. | ?
            none
            Who poisoned Count Orlo | 1 | Mina suspects poison | ?
            """, 1...1, into: &ledger)
        #expect(ledger.plotlines.map(\.title) == ["Who poisoned Count Orlo"])
        #expect(ledger.plotlines.first?.steps.map(\.text) == ["Mina suspects poison."])
        #expect(ledger.count == 1)
    }

    @Test("Nor is a step that begins with a name no note has")
    func strangerFirst() {
        var ledger = PlotLedger(language: "en")
        let note = Self.story[0]
        ledger.read(
            "Who poisoned Orlo? | 1 | Vance poisons Orlo. | ?\nWho poisoned Orlo? | 1 | Mina suspects poison. | ?",
            of: [note], raw: [note.text], known: RecapText.words(in: note.text, from: 2), names: ["vance", "orlo", "mina"]
        )
        #expect(ledger.plotlines.first?.steps.map(\.text) == ["Mina suspects poison."])
    }

    @Test("The capitals of a title are not names")
    func titleCase() {
        var ledger = PlotLedger(language: "en")
        read("Who Really Poisoned The Old Count? | 1 | Mina suspects poison. | ?", 1...1, into: &ledger)
        #expect(ledger.plotlines.map(\.title) == ["Who Really Poisoned The Old Count?"])
    }

    @Test("Few new ones at a time, the same question asked again is the same one, and one answered at once is none")
    func keepsFew() {
        var ledger = PlotLedger(language: "en")
        read("""
            Who poisoned Orlo? | 1 | Orlo is found dead. | ?
            Who poisoned Count Orlo? | 2 | Vance finds arsenic in the glass. | ?
            What is in the glass? | 2 | There is arsenic in the glass. | !
            What will Mina do? | 2 | Mina meets Doctor Vance. | ?
            Can Vance be trusted? | 2 | Mina meets Doctor Vance. | ?
            """, 1...2, into: &ledger)
        #expect(ledger.plotlines.map(\.title) == ["Who poisoned Orlo?"])
        #expect(ledger.plotlines[0].steps.count == 2)
    }

    @Test("Gone back, nothing written with what comes next is shown")
    func goesBack() {
        var ledger = begun()
        read("A | 4 | Tom finds the letter. | ?", 4...4, into: &ledger)
        #expect(ledger.plotlines[0].upTo(3)?.steps.map(\.chapter) == [1, 2])
        // Chapters 1 to 3 were read together.
        #expect(ledger.plotlines[0].upTo(2) == nil)
        #expect(ledger.goesFurther(than: Array(Self.story.prefix(3))))
        #expect(!ledger.goesFurther(than: Self.story))
        #expect(ledger.matching(Array(Self.story.prefix(3))) == begun())
        #expect(ledger.matching(Array(Self.story.prefix(2))).count == 0)
    }

    @Test("A note that changed is read again, and all that follow it")
    func changes() {
        var ledger = begun()
        read("A | 4 | Tom finds the letter. | ?", 4...4, into: &ledger)
        var story = Self.story
        #expect(ledger.matching(story) == ledger)
        story[3].text = "Tom burns the letter."
        #expect(ledger.matching(story) == begun())
        // One that was missing.
        #expect(ledger.matching([(0, "Prologue.")] + story).count == 0)
    }

    @Test("Ten chapters at a time at most, fewer when they are long")
    func batches() {
        let notes: [PlotLedger.Note] = (1...23).map { ($0, "twenty characters...") }
        #expect(PlotLedger.batches(of: notes, room: 9_000).map(\.count) == [10, 10, 3])
        #expect(PlotLedger.batches(of: notes, room: 100).map(\.count) == [5, 5, 5, 5, 3])
        #expect(PlotLedger.batches(of: notes, room: 5).count == 23)
        #expect(PlotLedger.batches(of: [], room: 5).isEmpty)
    }

    @Test("Names in French, and a question with a letter that is a word")
    func french() {
        var ledger = PlotLedger(language: "fr")
        let note = "Le comte d’Orlo est retrouvé mort. Mina soupçonne un empoisonnement."
        let known = RecapText.words(in: note, from: 2)
        ledger.read(
            "Qui a empoisonné le comte d’Orlo ? | 1 | Mina soupçonne un empoisonnement. | ?", of: [(1, note)], raw: [note], known: known
        )
        #expect(ledger.plotlines.count == 1)
        ledger.read(
            "À qui profite la mort d’Orlo ? | 2 | On retrouve Mina. | ?", of: [(2, "Mina est retrouvée.")], raw: [""], known: known
        )
        #expect(ledger.plotlines.map(\.title) == ["Qui a empoisonné le comte d’Orlo ?", "À qui profite la mort d’Orlo ?"])
    }
}
