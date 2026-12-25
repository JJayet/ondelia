import Foundation
import Observation

/// What the Librarian keeps of what the listener said: lasting tastes in books, in a few words each. On
/// this device only, and never a mood.
@MainActor
@Observable
final class LibrarianTastes {
    static let shared = LibrarianTastes()
    static let key = "librarian.tastes"
    /// All of them are read at each answer; past this, the oldest goes.
    static let limit = 30

    /// Oldest first.
    private(set) var notes: [String]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        notes = defaults.stringArray(forKey: Self.key) ?? []
    }

    func keep(_ note: String) {
        guard !notes.contains(note) else { return }
        notes = Array((notes + [note]).suffix(Self.limit))
        defaults.set(notes, forKey: Self.key)
    }

    func forget(_ note: String) {
        notes.removeAll { $0 == note }
        defaults.set(notes, forKey: Self.key)
    }
}
