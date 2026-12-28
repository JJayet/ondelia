import Foundation
@testable import Isora
import Testing

@Suite("The passages a question is answered from")
struct RecapPassageTests {
    private func passage(_ chapter: Int, _ text: String) -> RecapPassage {
        RecapPassage(chapter: chapter, start: Double(chapter) * 600, text: text)
    }

    @Test("Those that share its rare words, then the last ones, in order and within the room")
    func relevant() {
        let passages = [
            passage(1, "Hekla hides the key in the stove."), passage(2, "Hekla sleeps."), passage(3, "Hekla drives."),
            passage(4, "Hekla waits.")
        ]
        func found(_ question: String, room: Int) -> [Int] {
            RecapPassage.relevant(passages, to: question, notes: [], room: room).map(\.chapter)
        }
        #expect(found("Where did Hekla put the key?", room: 75) == [1, 4])
        #expect(found("And then?", room: 60) == [3, 4])
        #expect(found("Where did Hekla put the key?", room: 1_000) == [1, 2, 3, 4])
        #expect(found("Where did Hekla put the key?", room: 10).isEmpty)
    }

    @Test("A question in another language than the audiobook finds the chapter through its note")
    func anotherLanguage() {
        let passages = [passage(1, "She burns the letter."), passage(2, "They leave the farm."), passage(3, "It snows.")]
        let notes = [(number: 1, text: "Elle brûle la lettre."), (number: 2, text: "Ils quittent la ferme."), (number: 3, text: "Il neige.")]
        let found = RecapPassage.relevant(passages, to: "Pourquoi quittent-ils la ferme ?", notes: notes, room: 40)
        #expect(found.map(\.chapter) == [2])
    }

    @Test("The passage an answer comes from is the one that says the same, or none")
    func best() {
        let passages = [passage(1, "Hekla sleeps in the kitchen."), passage(2, "Hekla hides the silver key under the stove.")]
        #expect(RecapPassage.best(among: passages, for: "The silver key is under the stove.")?.chapter == 2)
        #expect(RecapPassage.best(among: passages, for: "Hekla leaves for Iceland.") == nil)
        #expect(RecapPassage.best(among: [], for: "Anything at all") == nil)
    }

    @Test("What is played of it stops where the listener is")
    func heard() {
        #expect(RecapPassage.heard(from: 100, upTo: 900) == 100..<160)
        #expect(RecapPassage.heard(from: 100, upTo: 130) == 100..<130)
        #expect(RecapPassage.heard(from: 100, upTo: 102) == nil)
        #expect(RecapPassage.heard(from: 100, upTo: 50) == nil)
    }

    @Test("Whole sentences, about a minute each")
    func cut() {
        let words = (0..<600).map {
            TranscriptionSegment(text: $0 % 10 == 9 ? " word." : " word", start: Double($0), end: Double($0) + 1)
        }
        let passages = RecapPassage.passages(in: words, of: 3)
        #expect(passages.count == 4)
        #expect(passages.allSatisfy { $0.chapter == 3 && $0.text.count < 1_000 && $0.text.hasSuffix(".") })
        #expect(passages[1].start == 190)
    }
}
