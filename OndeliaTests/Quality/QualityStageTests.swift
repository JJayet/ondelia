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
        let answers = try await stage.answers(to: ["Who put out the lantern?", "What is on Gull Island, and in the infirmary of Varde?"])
        #expect(answers.count == 2)

        let given = echo.told.joined(separator: "\n").replacingOccurrences(of: "What is on Gull Island, and in the infirmary of Varde?", with: "")
        #expect(given.contains("watching the grey boat pull at its rope"))
        #expect(QualityCheck(never: QualityStory.unheard).faults(in: given).isEmpty)
        #expect(!given.contains("Pim comes running"))
    }

    @Test("A check says what is missing, what should not be there, and what is too long")
    func checks() {
        let check = QualityCheck(says: [["sand"], ["hale", "harbourmaster"]], never: ["varde"], words: 1...6)
        #expect(check.faults(in: "The Harbourmaster’s ship carried Sand.").isEmpty)
        #expect(check.faults(in: "Hale is in Varde now, far away.") == ["does not say sand", "says “varde”", "is 7 words long"])
        #expect(QualityCheck(says: [QualityCheck.unknown]).faults(in: "The notes don’t say.").isEmpty)
    }
}
