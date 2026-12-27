import Foundation
import LibraryModels
import SwiftData

// MARK: - Writing notes
extension ChapterNotes {
    /// Returns why it stopped before the end, if it did.
    func run(_ job: Job) async -> RecapFailure? {
        do {
            guard canWrite else { throw RecapFailure.unavailable }
            let hear = try await openEar(job.audio, job.isAsked)
            // Cut short, it goes on from where it was.
            let done = progress?.done ?? 0
            progress?.heard = Double(done)
            let chapters = Array(job.chapters.dropFirst(done))
            // They are heard while others are written: in the background, the system lets the model write only now
            // and then.
            for try await (chapter, words) in heard(chapters, for: job, by: hear) {
                try Task.checkCancellation()
                guard isWanted(job) else { return nil }
                let (text, mind) = try await patientNote(on: chapter, for: job, from: words)
                // The audiobook may have left the Library meanwhile.
                guard isInLibrary(job.audiobookID) else { return nil }
                keep(text, of: chapter, in: job.audiobookID, by: mind)
                progress?.done += 1
            }
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            Log.transcription.debug("📝 ChapterNotes: Stopped: \(error)")
            return error as? RecapFailure ?? .unheard
        }
    }

    /// How much is heard at a time, in audio: as many blocks as `RecapEar` takes. A long chapter fills it alone,
    /// short ones share it.
    private static let ahead = 3 * HeardWords.block

    /// The words of `chapters`, one after another, as fast as they are recognised.
    private func heard(
        _ chapters: [RecapChapter], for job: Job, by hear: @escaping Ear
    ) -> AsyncThrowingStream<(RecapChapter, String), any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: (RecapChapter, String).self)
        let hearing = Task {
            do {
                try await withThrowingTaskGroup(of: (Int, String).self) { group in
                    var (words, next, underWay) = ([Int: String](), 0, TimeInterval(0))
                    func tell(_ index: Int, _ text: String) {
                        words[index] = text
                        underWay -= chapters[index].duration
                        while let text = words.removeValue(forKey: next) {
                            continuation.yield((chapters[next], text))
                            next += 1
                        }
                    }
                    let ahead = job.isAsked || !isInBackground() ? Self.ahead : 1
                    for (index, chapter) in chapters.enumerated() {
                        while underWay >= ahead, let (done, text) = try await group.next() { tell(done, text) }
                        guard isWanted(job) else { break }
                        underWay += chapter.duration
                        group.addTask { (index, try await self.words(of: chapter, by: hear)) }
                    }
                    while let (done, text) = try await group.next() { tell(done, text) }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in hearing.cancel() }
        return stream
    }

    /// Half an hour at a time: long chapters show that they get on.
    private func words(of chapter: RecapChapter, by hear: Ear) async throws -> String {
        var words: [String] = []
        let parts = HeardWords.parts(of: chapter.range)
        for part in parts {
            try Task.checkCancellation()
            do {
                words.append(try await hear(part))
            } catch {
                // Known only once the chapters before it are written: the app may be back on screen by then.
                if isInBackground(), !Task.isCancelled { hasSlept = true }
                throw error
            }
            progress?.heard += 1 / Double(parts.count)
        }
        return words.joined(separator: " ")
    }

    private func isWanted(_ job: Job) -> Bool {
        (job.isAsked || CreditsDetector.deviceIsWilling) && isInLibrary(job.audiobookID)
    }

    /// Asked for by the listener and out of sight, it waits for its turn as long as it takes.
    private func patientNote(
        on chapter: RecapChapter, for job: Job, from words: String
    ) async throws -> (text: String, mind: any RecapMind) {
        while true {
            do {
                return try await note(on: chapter, of: job.book, from: words)
            } catch RecapFailure.later where job.isAsked && isInBackground() {
                for _ in 0..<15 where isInBackground() { try await Task.sleep(for: .seconds(2)) }
            }
        }
    }

    /// The note, and who wrote it. Empty when this chapter cannot have one, whoever asks. Throws what may work
    /// another time.
    ///
    /// Hearing a chapter takes a while, so who writes is asked after it: the listener may have chosen this device
    /// over their ChatGPT since.
    func note(
        on chapter: RecapChapter, of book: RecapBook, from transcript: String
    ) async throws -> (text: String, mind: any RecapMind) {
        guard let mind = mind() else { throw RecapFailure.unavailable }
        // Music, or a language that is not the audiobook's.
        guard transcript.split(whereSeparator: \.isWhitespace).count >= 40 else { return ("", mind) }
        do {
            return (try await mind.note(on: transcript, of: chapter, in: book), mind)
        } catch let failure as RecapFailure where failure.isPassing {
            throw failure
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return ("", mind)
        }
    }

    func keep(_ text: String, of chapter: RecapChapter, in audiobookID: UUID, by mind: any RecapMind) {
        guard let context else { return }
        for record in records(for: audiobookID)
        where ChapterNote(range: record.start..<max(record.start, record.end), text: "").covers(chapter) {
            // A failure takes the place of the same writer's only. The others say that they tried, or have the words.
            if !text.isEmpty || record.text.isEmpty && record.writer == mind.writer.rawValue { context.delete(record) }
        }
        context.insert(ChapterNoteModel(
            audiobookID: audiobookID, start: chapter.range.lowerBound, end: chapter.range.upperBound, text: text,
            language: Self.language, writer: mind.writer, writerVersion: mind.version
        ))
        store.save()
        // Another writer may do better with them than none.
        if !text.isEmpty { HeardWords(of: audiobookID, in: files).drop(chapter.range) }
        revision += 1
    }

    /// The language of the app, which notes and recaps are written and read in.
    static var language: String { Bundle.main.preferredLocalizations.first ?? "en" }
}
