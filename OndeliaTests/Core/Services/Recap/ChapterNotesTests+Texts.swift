import Foundation
@testable import Isora
import LibraryModels
import Testing

/// Summaries written from the chapters themselves, by who has room to read them.
extension ChapterNotesTests {
    private final class Asked: @unchecked Sendable { var requests: [String] = [] }

    /// Keeps `text` as what was heard from `start` on.
    func say(_ text: String, at start: TimeInterval, for duration: TimeInterval = 300) {
        let said = text.split(separator: " ").enumerated().map { index, word in
            TranscriptionSegment(text: " \(word)", start: start + Double(index), end: start + Double(index) + 1)
        }
        HeardWords(of: audiobook.id, in: notes.files).keep(said, of: start..<start + duration, in: "en")
    }

    @Test("With room for them, the recap reads the chapters word for word, and the notes on those it has no words of")
    func recapFromTheText() async throws {
        let asked = Asked()
        notes.mind = { Scribe(answers: { asked.requests.append($0); return Self.told(4) }, textRoom: 9_000) }
        say("Then Ned Landde hid the key.", at: 1_800, for: 600)
        say("The secret comes next.", at: 2_400, for: 600)
        try await prepared()
        #expect(try await notes.recap(of: audiobook).sentences == [Self.told(4)])
        let requests = asked.requests.filter { $0.contains("comes back to it after many days") }
        let request = try #require(requests.first)
        #expect(requests.count == 1)
        #expect(request.contains("## Chapter 4\nThen Ned Lande hid the key."))
        #expect(request.contains("only a note\n\(Self.told(3))"))
        #expect(!request.contains("secret"))
    }

    @Test("Refused, or too much for now, the text of the chapters gives way to their notes", arguments: [
        RecapFailure.unwritable, .later
    ])
    func refusedText(failure: RecapFailure) async throws {
        notes.mind = { Scribe(answers: { _ in throw failure }, textRoom: 9_000) }
        say("Then Ned Lande hid the key.", at: 1_800, for: 600)
        try await prepared()
        #expect(try await notes.recap(of: audiobook).sentences == (1...4).map { Self.told($0) })
    }

    @Test("A part of the story is written again, once, when there are more words to write it from")
    func partFromTheText() async throws {
        let asked = Asked()
        notes.mind = { Scribe(answers: { asked.requests.append($0); return "Under the Sea\n\(Self.told(1))" }, textRoom: 9_000) }
        try await prepared()
        for _ in 0..<2 { _ = try await notes.story(of: audiobook) }
        func parts() -> [String] { asked.requests.filter { $0.contains("title of two to five words") } }
        #expect(parts().count == 1)
        say("Then Ned Lande hid the key.", at: 0, for: 600)
        for _ in 0..<2 { _ = try await notes.story(of: audiobook) }
        #expect(parts().count == 2)
        #expect(parts().last?.contains("## Chapter 1\nThen Ned Lande hid the key.") == true)
    }

    @Test("What came before is there to understand, and the words wanted first are the last ones")
    func source() async throws {
        let book = RecapBook(title: "Dune")
        let told = RecapSource(before: ["Paul leaves."], chapters: [(2, "He fights.")], texts: [2: "He drew."]).told(of: book)
        #expect(told.contains("do not tell it:\n\nPaul leaves."))
        #expect(told.contains("## Chapter 2\nHe drew."))
        #expect(!told.contains("He fights."))
        try await prepared()
        say("One two three.", at: 1_200, for: 600)
        say("Four five six.", at: 1_800, for: 600)
        let source = await notes.source(of: [(3, "a"), (4, "b")], in: audiobook, room: 20)
        #expect(source?.texts == [4: "Four five six."])
        #expect(source?.before == [Self.told(1), Self.told(2)])
        #expect(await notes.source(of: [(3, "a")], in: audiobook, room: 0) == nil)
    }
}
