import Foundation
import LibraryModels
import SwiftData

// MARK: - What there is, and what there could be
extension ChapterNotes {
    func notes(for audiobookID: UUID) -> [ChapterNote] {
        once(\.notes, for: audiobookID) {
            records(for: audiobookID).map {
                ChapterNote(
                    range: $0.start..<max($0.start, $0.end), text: $0.text, writer: $0.writer, version: $0.writerVersion,
                    writtenAt: $0.writtenAt
                )
            }
        }
    }

    /// Reads the store only when a record changed since the last time, or the store itself did.
    func once<Value>(_ kind: WritableKeyPath<Known, [UUID: Value]>, for audiobookID: UUID, read: () -> Value) -> Value {
        // Read whatever is known: this is what the views watch.
        let revision = revision
        guard let context else { return read() }
        if known.revision != revision || known.context != ObjectIdentifier(context) {
            known = Known(revision: revision, context: ObjectIdentifier(context))
        }
        if let value = known[keyPath: kind][audiobookID] { return value }
        let value = read()
        known[keyPath: kind][audiobookID] = value
        return value
    }

    func records(for audiobookID: UUID) -> [ChapterNoteModel] {
        (try? context?.fetch(FetchDescriptor<ChapterNoteModel>(predicate: #Predicate { $0.audiobookID == audiobookID }))) ?? []
    }

    /// What the story is told in: see `RecapUnit`.
    static func unit(of audiobook: AudiobookModel) -> RecapUnit {
        RecapPlan.isCut(audiobook.chapters.count, lasting: audiobook.duration) ? .part : .chapter
    }

    static func chapters(of audiobook: AudiobookModel) -> [RecapChapter] {
        guard unit(of: audiobook) == .chapter else { return RecapPlan.parts(of: audiobook.duration) }
        return audiobook.sortedChapters.enumerated().map { index, chapter in
            RecapChapter(
                number: index + 1, title: chapter.displayTitle,
                range: chapter.startTime..<max(chapter.startTime, chapter.endTime)
            )
        }
    }

    /// The chapters behind the listener. All of them once the audiobook is finished.
    static func heard(in audiobook: AudiobookModel) -> [RecapChapter] {
        RecapPlan.heard(chapters(of: audiobook), upTo: audiobook.isFinished ? .infinity : audiobook.latestPosition)
    }

    /// The chapters heard that have no note yet and could have one. Empty where nobody can write.
    func unwritten(in audiobook: AudiobookModel) -> [RecapChapter] {
        guard let mind = mind(), audio(audiobook) != nil else { return [] }
        return RecapPlan.unwritten(
            Self.heard(in: audiobook), in: notes(for: audiobook.id), writer: mind.writer.rawValue, version: mind.version
        )
    }

    /// Whether the last chapters heard all have their note, or were given up: a recap leaves nothing out.
    func isUpToDate(on audiobook: AudiobookModel) -> Bool {
        let missing = unwritten(in: audiobook)
        return !Self.heard(in: audiobook).suffix(RecapPlan.chaptersTold).contains { missing.contains($0) }
    }

    /// Whether it will be soon, with nothing asked: only the chapters `catchUp` writes are missing.
    func isCatchingUp(on audiobook: AudiobookModel) -> Bool {
        guard isWriting(about: audiobook.id), !isPreparing(audiobook.id) else { return false }
        let missing = unwritten(in: audiobook)
        let told = Self.heard(in: audiobook).suffix(RecapPlan.chaptersTold)
        return !told.dropLast(Self.caughtUp).contains { missing.contains($0) }
    }

    func isInLibrary(_ audiobookID: UUID) -> Bool { audiobook(audiobookID) != nil }

    func audiobook(_ id: UUID) -> AudiobookModel? {
        var descriptor = FetchDescriptor<AudiobookModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context?.fetch(descriptor).first
    }
}
