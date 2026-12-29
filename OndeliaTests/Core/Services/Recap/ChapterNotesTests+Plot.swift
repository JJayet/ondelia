import Foundation
@testable import Isora
import LibraryModels
import Testing

/// What the story left open.
extension ChapterNotesTests {
    private final class Asked: @unchecked Sendable { var requests: [String] = [] }

    /// Finds one plotline, and a step of it in each chapter it reads.
    private func following(_ asked: Asked, failing: RecapFailure? = nil) {
        notes.mind = {
            Scribe(answers: { request in
                guard request.contains("Follow the plotlines") else { return "" }
                asked.requests.append(request)
                if let failing { throw failing }
                let name = request.contains("\nA. ") ? "A" : "Why does Ned Lande dive?"
                return request.matches(of: /Chapter (\d+): (.*)/).map { "\(name) | \($0.1) | \($0.2) | ?" }.joined(separator: "\n")
            })
        }
    }

    @Test("Found in the notes, kept, and only the chapters heard since are read")
    func plot() async throws {
        let asked = Asked()
        following(asked)
        // They come with the notes the listener asks for.
        try await prepared()
        #expect(notes.plotlines(of: audiobook).count == 1)
        try await notes.followPlot(of: audiobook)
        #expect(notes.plotlines(of: audiobook).map(\.title) == ["Why does Ned Lande dive?"])
        #expect(notes.plotlines(of: audiobook).first?.steps.map(\.chapter) == [1, 2, 3, 4])
        #expect(asked.requests.count == 1)

        audiobook.currentPosition = 3_000
        try await prepared()
        try await notes.followPlot(of: audiobook)
        #expect(asked.requests.count == 2)
        let last = try #require(asked.requests.last)
        #expect(last.contains("A. Why does Ned Lande dive? \(Self.told(4))"))
        #expect(last.contains("Chapter 5: ") && !last.contains("Chapter 4: "))
        #expect(notes.plotlines(of: audiobook).first?.lastChapter == 5)

        // Another launch: what was kept is there, with nobody to ask.
        notes.ledgers = [:]
        notes.mind = { nil }
        notes.findPlot(of: audiobook)
        #expect(notes.plotlines(of: audiobook).first?.steps.count == 5)
        try await notes.followPlot(of: audiobook)
    }

    @Test("Gone back, the listener sees nothing of what follows, and finds it again further on")
    func plotGoneBack() async throws {
        let asked = Asked()
        following(asked)
        try await prepared()
        try await notes.followPlot(of: audiobook)
        audiobook.currentPosition = 1_200
        #expect(notes.plotlines(of: audiobook).isEmpty)
        try await notes.followPlot(of: audiobook)
        #expect(notes.plotlines(of: audiobook).first?.steps.map(\.chapter) == [1, 2])
        #expect(asked.requests.last?.contains(Self.told(3)) == false)
        audiobook.currentPosition = 2_400
        notes.mind = { nil }
        notes.ledgers = [:]
        try await notes.followPlot(of: audiobook)
        #expect(notes.plotlines(of: audiobook).first?.steps.count == 4)
    }

    @Test("What moved since the listener last looked is new, and nothing is the first time")
    func plotIsNew() async throws {
        following(Asked())
        try await prepared()
        try await notes.followPlot(of: audiobook)
        let id = audiobook.id
        func new() -> [Int] {
            notes.plotlines(of: audiobook).flatMap(\.steps).filter { notes.isNew($0, of: id) }.map(\.chapter)
        }
        #expect(new().isEmpty)
        notes.sawPlot(of: id)
        audiobook.currentPosition = 3_000
        try await prepared()
        notes.ledgers = [:]
        try await notes.followPlot(of: audiobook)
        #expect(new() == [5])
        notes.sawPlot(of: id)
        #expect(new().isEmpty)
    }

    @Test("Looked at while the next ones are read, those seen stay seen")
    func plotSeenMeanwhile() async throws {
        following(Asked())
        try await prepared()
        try await notes.followPlot(of: audiobook)
        let id = audiobook.id
        audiobook.currentPosition = 3_000
        // The note of the fifth chapter, without its plotlines.
        notes.keep(Self.told(5), of: try #require(ChapterNotes.heard(in: audiobook).last), in: id, by: Scribe())
        let gate = Gate()
        notes.mind = { SlowReader(gate: gate) }
        let reading = Task { try await notes.followPlot(of: audiobook) }
        try await gate.reached()
        notes.sawPlot(of: id)
        gate.open()
        try await reading.value
        #expect(notes.ledgers[id]?.seen == 4)
        let new = notes.plotlines(of: audiobook).flatMap(\.steps).filter { notes.isNew($0, of: id) }
        #expect(new.map(\.chapter) == [5])
        notes.ledgers = [:]
        notes.findPlot(of: audiobook)
        #expect(notes.ledgers[id]?.seen == 4)
    }

    /// Goes on with the first plotline once it is let through.
    private struct SlowReader: RecapMind {
        let writer = ChapterNoteModel.Writer.device
        let version = 1
        let room = 9_000
        let gate: Gate

        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String { "" }
        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String { "" }
        func answer(_ request: String, soFar: SoFar?) async throws -> String {
            await gate.pass()
            return "A | 5 | \(ChapterNotesTests.told(5)) | ?"
        }
    }

    @Test("What was read of a batch is kept when the rest has to wait")
    func plotHalves() async throws {
        let asked = Asked()
        try await prepared()
        // As if they had never been looked for.
        notes.ledgers = [:]
        notes.keep(PlotLedger(language: ChapterNotes.language), as: .plot, of: audiobook.id)
        notes.mind = {
            Scribe(answers: { request in
                asked.requests.append(request)
                let chapters = request.matches(of: /Chapter (\d+): (.*)/)
                if chapters.count == 4 { throw RecapFailure.unwritable }
                if chapters.contains(where: { $0.1 == "3" }) { throw RecapFailure.later }
                return chapters.map { "Why does Ned Lande dive? | \($0.1) | \($0.2) | ?" }.joined(separator: "\n")
            })
        }
        await #expect(throws: RecapFailure.later) { try await notes.followPlot(of: audiobook) }
        #expect(asked.requests.count == 3)
        #expect(notes.plotlines(of: audiobook).first?.steps.map(\.chapter) == [1, 2])
        await #expect(throws: RecapFailure.later) { try await notes.followPlot(of: audiobook) }
        #expect(asked.requests.last?.contains("Chapter 1: ") == false)
    }

    @Test("Chapters that cannot be told are tried alone, then left out; one that has to wait is asked again")
    func plotFails() async throws {
        let asked = Asked()
        following(asked, failing: .later)
        try await prepared()
        asked.requests = []
        await #expect(throws: RecapFailure.later) { try await notes.followPlot(of: audiobook) }
        #expect(asked.requests.count == 1)
        following(asked, failing: .unwritable)
        try await notes.followPlot(of: audiobook)
        // Four together, two by two, then one by one.
        #expect(asked.requests.count == 1 + 7)
        #expect(notes.plotlines(of: audiobook).isEmpty)
        try await notes.followPlot(of: audiobook)
        #expect(asked.requests.count == 1 + 7)
    }

    @Test("A name put right is right there too, and an audiobook that leaves takes its plotlines with it")
    func plotNames() async throws {
        following(Asked())
        try await prepared()
        try await notes.followPlot(of: audiobook)
        notes.fix("Lande", as: "Land", in: audiobook.id)
        #expect(notes.plotlines(of: audiobook).first?.title == "Why does Ned Land dive?")
        notes.forget(audiobook.id)
        notes.findPlot(of: audiobook)
        #expect(notes.plotlines(of: audiobook).isEmpty)
    }
}
