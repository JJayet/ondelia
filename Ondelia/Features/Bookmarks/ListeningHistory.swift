import Foundation
import LibraryModels

/// One stretch of listening to an audiobook, as the history lists it.
struct ListeningStretch: Identifiable, Equatable {
    let id: UUID
    let date: Date
    /// Time spent, whatever the speed.
    let seconds: TimeInterval
    let start: TimeInterval
    let end: TimeInterval

    /// Shorter than this is a tap on Play, not listening.
    static let shortest: TimeInterval = 30

    /// `sessions` of one audiobook that know where they were, latest first.
    static func all(of audiobookID: UUID, in sessions: [ListeningSessionModel]) -> [ListeningStretch] {
        sessions.compactMap { session in
            guard session.bookID == audiobookID, session.seconds >= shortest,
                  let start = session.startPosition, let end = session.endPosition else { return nil }
            return ListeningStretch(id: session.id, date: session.startedAt, seconds: session.seconds, start: start, end: end)
        }
        .sorted { $0.date > $1.date }
    }
}
