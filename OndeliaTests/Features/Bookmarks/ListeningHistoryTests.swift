import Foundation
import LibraryModels
import Testing
@testable import Isora

@MainActor
@Suite("Listening history")
struct ListeningHistoryTests {
    private let book = AudiobookModel(title: "Dune", duration: 3600)

    private func session(
        of book: AudiobookModel, at seconds: TimeInterval, lasting: TimeInterval, from start: Double?, to end: Double?
    ) -> ListeningSessionModel {
        let session = ListeningSessionModel(book: book, startedAt: Date(timeIntervalSince1970: seconds), seconds: lasting)
        session.startPosition = start
        session.endPosition = end
        return session
    }

    @Test("Latest first, and only this audiobook's sessions that know where they were")
    func stretches() {
        let other = AudiobookModel(title: "Emma", duration: 3600)
        let listed = ListeningStretch.all(of: book.id, in: [
            session(of: book, at: 100, lasting: 600, from: 0, to: 600),
            session(of: other, at: 200, lasting: 600, from: 0, to: 600),
            session(of: book, at: 300, lasting: 600, from: nil, to: nil),
            session(of: book, at: 400, lasting: 5, from: 600, to: 605),
            session(of: book, at: 500, lasting: 60, from: 600, to: 720)
        ])
        #expect(listed.map(\.start) == [600, 0])
        #expect(listed.map(\.end) == [720, 600])
    }
}
