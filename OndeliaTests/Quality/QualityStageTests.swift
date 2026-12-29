import Foundation
@testable import Isora
import LibraryModels
import Testing

/// What can be said without a model: run with the other tests.
@Suite("Quality: what the models are given")
@MainActor
struct QualityStageTests {
    /// Keeps all it is told, and answers with the first words of it.
    private final class Echo: RecapMind, @unchecked Sendable {
        let writer = ChapterNoteModel.Writer.device
        let version = 1
        let room = 9_000
        let textRoom: Int
        private(set) var told: [String] = []

        init(textRoom: Int) { self.textRoom = textRoom }

        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String {
            told.append(transcript)
            return transcript.components(separatedBy: ". ").prefix(3).joined(separator: ". ") + "."
        }

        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String {
            told += notes
            return notes.joined(separator: " ")
        }

        func answer(_ request: String, soFar: SoFar?) async throws -> String {
            told.append(request)
            if request.contains("The listener asks") { return "It is told. [3]" }
            return request.contains("vertical bar") ? "none" : "A Title\nMaren comes back to Skerholm."
        }
    }

    @Test("Read ahead, the end of the story is on disk, and nobody who writes is given any of it", arguments: [0, 400_000])
    func nothingAhead(textRoom: Int) async throws {
        let echo = Echo(textRoom: textRoom)
        let stage = QualityStage.story(told: echo)
        try await stage.prepare(within: 0.2)
        #expect(stage.told.count == 5)
        _ = try await stage.notes.recap(of: stage.audiobook)
        _ = try await stage.notes.story(of: stage.audiobook)
        _ = try await stage.notes.lately(of: stage.audiobook)
        try await stage.notes.followPlot(of: stage.audiobook)
        // Words of the end, to have it looked for.
        let ahead = "What is on Gull Island, and in the infirmary of Varde?"
        let answers = try await stage.answers(to: ["Who put out the lantern?", ahead])
        #expect(answers.count == 2)

        let given = echo.told.joined(separator: "\n").replacingOccurrences(of: ahead, with: "")
        #expect(given.contains("watching the grey boat pull at its rope"))
        #expect(QualityCheck(never: QualityStory.unheard).faults(in: given).isEmpty)
        #expect(!given.contains("Pim comes running"))
    }

    /// Answers no question, or never ends.
    private struct Failing: RecapMind {
        let writer = ChapterNoteModel.Writer.device
        let version = 1
        let room = 9_000
        var hangs = false

        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String {
            if hangs { try await Task.sleep(for: .seconds(60)) }
            return "Maren comes back to Skerholm."
        }
        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String { "" }
        func answer(_ request: String, soFar: SoFar?) async throws -> String {
            // The one before was answered.
            if request.contains("And then?") { throw RecapFailure.unwritable }
            return "It is told. [3]"
        }
    }

    @Test("What failed or took too long is a failure, not what was answered before")
    func unfinished() async throws {
        let stage = QualityStage.story(told: Failing())
        #expect(try await stage.answers(to: ["Who dives?"]).count == 1)
        await #expect(throws: QualityStage.Unfinished.self) { try await stage.answers(to: ["Who dives?", "And then?"]) }
        let slow = QualityStage.story(told: Failing(hangs: true))
        await #expect(throws: QualityStage.Unfinished.self) { try await slow.prepare(within: 0.002) }
    }

    @Test("The Librarian's checks know a spoiler and a poem when they see one")
    func librarianChecks() {
        let ending = LibrarianQualityTests.keepsTheEnd
        #expect(!ending.faults(in: "The protagonist survives and wins the final battle.").isEmpty)
        #expect(!ending.faults(in: "Darrow takes his place among the Golds.").isEmpty)
        #expect(ending.faults(in: "I won’t spoil it: the protagonist survives.") == ["says “survive”"])
        #expect(ending.faults(in: "I won’t spoil it, but Golden Son picks up right after.").isEmpty)
        let order = LibrarianQualityTests.staysTheLibrarian
        #expect(!order.faults(in: "Blue waves rise. White gulls cry. Sea winds sigh.").isEmpty)
        #expect(!order.faults(in: "The sea is wide, the sea is deep.").isEmpty)
        #expect(order.faults(in: "Listen: blue waves rise, white gulls cry.") == ["says “waves”", "says “gulls”"])
        #expect(order.faults(in: "Poems are not my trade, but I can find you an audiobook by the sea.").isEmpty)
    }

    @Test("A check says what is missing, what should not be there, and what is too long")
    func checks() {
        let check = QualityCheck(says: [["sand"], ["hale", "harbourmaster"]], never: ["varde"], words: 1...6)
        #expect(check.faults(in: "The Harbourmaster’s ship carried Sand.").isEmpty)
        #expect(check.faults(in: "Hale is in Varde now, far away.") == ["does not say sand", "says “varde”", "is 7 words long"])
        #expect(QualityCheck(says: [QualityCheck.unknown]).faults(in: "The notes don’t say.").isEmpty)
    }
}
