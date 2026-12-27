import Foundation
import LibraryModels

/// The people of an audiobook, as they are kept.
private struct RecapCast: Codable {
    var people: [RecapPerson]
    /// The notes they were found in.
    let notes: [String]
    let language: String
}

// MARK: - Who is in the story
extension ChapterNotes {
    /// Finds them again when there are new notes. Those known already stay in sight meanwhile.
    func meetPeople(of audiobook: AudiobookModel) async throws {
        let id = audiobook.id
        let task = meeting[id] ?? Task {
            defer { meeting[id] = nil }
            try await findPeople(in: audiobook)
        }
        meeting[id] = task
        try await task.value
    }

    private func findPeople(in audiobook: AudiobookModel) async throws {
        let id = audiobook.id
        let raw = RecapPlan.written(Self.heard(in: audiobook), in: notes(for: id))
        guard !raw.isEmpty else { return people[id] = [] }
        let fixes = fixes(for: id)
        if let known: RecapCast = kept(.people, of: id), known.language == Self.language {
            // Gone back since, the listener would read of what comes next.
            people[id] = known.notes.count > raw.count ? nil : known.people.map { $0.fixed(by: fixes) }
            if known.notes == raw.map(\.text) { return }
        }
        guard let mind = mind() else { throw RecapFailure.unavailable }
        let notes = raw.map { (number: $0.number, text: fixes.applied(to: $0.text)) }
        let isFirst = people[id]?.isEmpty != false
        var found: [RecapPerson] = []
        // The end first: whoever the listener left the story with.
        for part in Self.parts(of: notes, room: mind.room).reversed() {
            let request = mind.people(in: part.map(\.text), of: RecapBook(of: audiobook))
            let known = found
            let text = try await mind.answer(request) { [weak self] text in
                guard let self, isFirst, !Task.isCancelled else { return }
                let people = Self.merged(known, RecapPerson.people(in: text, from: notes, isWhole: false))
                if people != self.people[id] { self.people[id] = people }
            }
            found = Self.merged(found, RecapPerson.people(in: text, from: notes))
        }
        try Task.checkCancellation()
        guard isInLibrary(id) else { throw CancellationError() }
        guard !found.isEmpty else { throw RecapFailure.unwritable }
        people[id] = found
        keep(RecapCast(people: found, notes: raw.map(\.text), language: Self.language), as: .people, of: id)
        // The transcript writes their names as they are here.
        reload()
    }

    /// Those found last, whoever they are by now.
    func castKept(of audiobookID: UUID) -> [RecapPerson] {
        (kept(.people, of: audiobookID) as RecapCast?)?.people ?? []
    }

    /// Those not known yet, after the others.
    private static func merged(_ known: [RecapPerson], _ new: [RecapPerson]) -> [RecapPerson] {
        known + new.filter { person in !known.contains { $0.isSame(as: person) } }
    }

    /// As many notes at a time as whoever writes can read.
    private static func parts(of notes: [(number: Int, text: String)], room: Int) -> [[(number: Int, text: String)]] {
        var parts: [[(number: Int, text: String)]] = [[]]
        var length = 0
        for note in notes {
            if length + note.text.count > room, parts.last?.isEmpty == false {
                parts.append([])
                length = 0
            }
            parts[parts.count - 1].append(note)
            length += note.text.count
        }
        return parts
    }
}
