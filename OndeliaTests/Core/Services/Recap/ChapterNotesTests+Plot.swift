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
