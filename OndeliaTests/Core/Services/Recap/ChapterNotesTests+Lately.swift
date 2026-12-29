import Foundation
@testable import Isora
import LibraryModels
import Testing

/// "I lost track": the last five minutes.
extension ChapterNotesTests {
    private final class Heard: @unchecked Sendable { var ranges: [Range<TimeInterval>] = [], requests: [String] = [] }

    /// A word every second, named after when it is said, and told in one sentence.
    private func wandering(textRoom: Int = 0) -> Heard {
        let heard = Heard()
        let words = HeardWords(of: audiobook.id, in: notes.files)
        notes.openEar = { _, _ in
            { range in
                heard.ranges.append(range)
                let said = stride(from: range.lowerBound, to: range.upperBound, by: 1).map {
                    TranscriptionSegment(text: " at\(Int($0))", start: $0, end: $0 + 1)
                }
                words.keep(said, of: range, in: "en")
                return said.text
            }
        }
        notes.mind = { Scribe(answers: { heard.requests.append($0); return "Ned Lande hides. He waits." }, textRoom: textRoom) }
        return heard
    }

    @Test("The last five minutes and no more, across chapters, without any note")
    func lastMinutes() async throws {
        let heard = wandering()
        audiobook.currentPosition = 1_300
        #expect(notes.canTellLately(of: audiobook))
        let recap = try await notes.lately(of: audiobook)
        #expect(recap.sentences == ["Ned Lande hides.", "He waits."])
        #expect(recap.position == 1_300)
        // By whole blocks of each chapter: those played are kept.
        #expect(heard.ranges == [900..<1_200, 1_200..<1_300])
        let request = try #require(heard.requests.first)
        #expect(request.contains("at1000 ") && request.contains("at1299"))
        #expect(!request.contains("at999 ") && !request.contains("at1300"))
        #expect(notes.notes(for: audiobook.id).isEmpty)
    }

    @Test("Asked again at once it is the same one; a while later, or after going back, another")
    func lastMinutesAgain() async throws {
        let heard = wandering()
        audiobook.currentPosition = 1_300
        let recap = try await notes.lately(of: audiobook)
        audiobook.currentPosition = 1_290
        #expect(try await notes.lately(of: audiobook) == recap)
        #expect(heard.requests.count == 1)
        #expect(notes.told(.lately, of: audiobook) == recap)
        audiobook.currentPosition = 1_340
        #expect(try await notes.lately(of: audiobook).position == 1_340)
        audiobook.currentPosition = 700
        #expect(notes.told(.lately, of: audiobook) == nil)
        #expect(try await notes.lately(of: audiobook).position == 700)
        #expect(heard.requests.count == 3)
    }

    @Test("Who has room for it is told what came before")
    func lastMinutesWithNotes() async throws {
        try await prepared()
        let heard = wandering(textRoom: 100_000)
        audiobook.currentPosition = 2_700
        _ = try await notes.lately(of: audiobook)
        #expect(heard.requests.first?.contains("so do not tell it:\n\n\(Self.told(3))\n\(Self.told(4))\n\n") == true)
    }

    @Test("Gone on while it is heard, the listener gets nothing from after they asked")
    func lastMinutesBound() async throws {
        audiobook.currentPosition = 2_700
        try await prepared()
        let heard = wandering(textRoom: 100_000)
        let gate = Gate()
        let hear = notes.openEar
        notes.openEar = { audio, downloads in
            let ear = try await hear(audio, downloads)
            return { range in
                await gate.pass()
                return try await ear(range)
            }
        }
        audiobook.currentPosition = 1_300
        let recap = Task { try await notes.lately(of: audiobook) }
        try await gate.reached()
        audiobook.currentPosition = 2_500
        gate.open()
        #expect(try await recap.value.position == 1_300)
        let request = try #require(heard.requests.first)
        #expect(request.contains(Self.told(2)) && !request.contains(Self.told(3)) && !request.contains(Self.told(4)))
    }

    @Test("Nothing to tell: too soon, at the end, in silence, or with nobody to write it")
    func noLastMinutes() async throws {
        audiobook.currentPosition = 40
        #expect(!notes.canTellLately(of: audiobook))
        audiobook.currentPosition = 900
        notes.openEar = { _, _ in { _ in "la la la" } }
        await #expect(throws: RecapFailure.unwritable) { try await notes.lately(of: audiobook) }
        notes.mind = { nil }
        #expect(!notes.canTellLately(of: audiobook))
        #expect(!notes.canTell(about: audiobook))
        await #expect(throws: RecapFailure.unavailable) { try await notes.lately(of: audiobook) }
    }

    @Test("At the start of an audiobook, it is too soon rather than a failure")
    func tooSoon() async throws {
        audiobook.currentPosition = 100
        #expect(notes.canTell(about: audiobook))
        #expect(notes.isTooSoon(for: .brief, in: audiobook) && !notes.isTooSoon(for: .lately, in: audiobook))
        audiobook.currentPosition = 200
        #expect(!notes.isTooSoon(for: .brief, in: audiobook))
        audiobook.currentPosition = 30
        #expect(notes.isTooSoon(for: .lately, in: audiobook))
    }
}
