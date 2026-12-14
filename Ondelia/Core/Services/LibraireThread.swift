import Foundation
import Observation

/// What the Librarian said this week and what the listener answered (design 16b), the books it
/// turned down, and a book just finished (16c). The Libraire screen, its thread sheet and the
/// Library card read it back.
///
/// shortcut: kept in this device's defaults, not synced; move it to SwiftData if the thread
/// should follow the listener to their other devices.
@MainActor
@Observable
final class LibraireThread {
    static let shared = LibraireThread()

    static let key = "recommendations.thread"
    static let rejectedKey = "recommendations.rejected"
    /// The thread shows a week.
    static let window: TimeInterval = 7 * 24 * 3600
    /// Turned-down books remembered; the oldest go first.
    static let rejectedLimit = 300

    struct Book: Codable, Hashable {
        let id: String
        let title: String
        let tag: String
        let duration: TimeInterval?
    }

    struct Entry: Codable, Identifiable, Hashable {
        var id = UUID()
        let date: Date
        let speaker: String
        /// The chip the listener answered with, before this line.
        let reply: String?
        let line: String
        let books: [Book]
    }

    private(set) var entries: [Entry]
    private(set) var rejected: [String]
    /// Set when playback reaches the end of a book: the prompt of design 16c. An id, not the
    /// model: observation compares old and new, and an old model can be gone by then.
    var finished: FinishedBook?

    struct FinishedBook: Identifiable, Equatable {
        let id: UUID
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        entries = saved.filter { $0.date > Date().addingTimeInterval(-Self.window) }
        rejected = defaults.stringArray(forKey: Self.rejectedKey) ?? []
    }

    /// The last turns, for the model to read back.
    var exchanges: [Recommender.Exchange] {
        entries.suffix(3).compactMap { entry in entry.reply.map { Recommender.Exchange(request: $0, reply: entry.line) } }
    }

    func record(speaker: String, reply: String?, line: String, picks: [Recommender.Pick], at date: Date = Date()) {
        entries.removeAll { $0.date <= date.addingTimeInterval(-Self.window) }
        // Opening the screen again repeats the opening: once in the thread is enough.
        if let last = entries.last, last.line == line, last.reply == reply { return }
        let books = picks.map { Book(id: $0.id, title: $0.candidate.title, tag: $0.tag, duration: $0.candidate.duration) }
        entries.append(Entry(date: date, speaker: speaker, reply: reply, line: line, books: books))
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Self.key) }
    }

    func reject(_ id: String) {
        guard !rejected.contains(id) else { return }
        rejected = Array((rejected + [id]).suffix(Self.rejectedLimit))
        defaults.set(rejected, forKey: Self.rejectedKey)
    }
}
