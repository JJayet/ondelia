import Foundation
import LibraryModels

// MARK: - The recap
//
// Made from the notes on the last chapters and from the part of the one under way that was heard, so it
// ends where the listener stopped. Kept in a file on this device: a play from the lock screen cannot wait
// for one to be written.
extension ChapterNotes {
    /// Whether to offer "Previously…" for `audiobook` now.
    func offersRecap(of audiobook: AudiobookModel) -> Bool {
        guard isDue(audiobook) else { return false }
        return ready[audiobook.id] != nil
            || !RecapPlan.told(Self.heard(in: audiobook), in: notes(for: audiobook.id)).isEmpty
    }

    private func isDue(_ audiobook: AudiobookModel) -> Bool {
        !audiobook.isFinished && audiobook.currentPosition > 0
            && RecapPlan.isDue(lastPlayed: audiobook.lastPlayed, days: RecapPlan.days)
    }

    /// Gets a recap ready if one is due: the audiobook's page is open, or the app is.
    func prepareRecap(of audiobook: AudiobookModel) async {
        guard isDue(audiobook), canWrite else { return }
        let id = audiobook.id
        await catchUp(on: audiobook)
        guard !Task.isCancelled, isInLibrary(id), offersRecap(of: audiobook) else { return }
        _ = try? await recap(of: audiobook)
    }

    /// The recap that ends where the listener is, written now if need be.
    func recap(of audiobook: AudiobookModel) async throws -> Recap {
        let id = audiobook.id
        while true {
            let position = audiobook.latestPosition
            if let kept = keptRecap(of: id), kept.isCurrent(at: position) {
                if ready[id] == nil { ready[id] = kept }
                return kept
            }
            // One at a time for each audiobook, whoever asks.
            let task = making[id] ?? Task {
                defer { making[id] = nil }
                guard isInLibrary(id) else { throw CancellationError() }
                return try await write(audiobook, upTo: position)
            }
            making[id] = task
            let recap = try await task.value
            try Task.checkCancellation()
            guard isInLibrary(id) else { throw CancellationError() }
            // The listener may have gone back while it was written: it would tell what they are about to hear.
            if !recap.isAhead(of: audiobook.latestPosition) { return recap }
        }
    }

    private func write(_ audiobook: AudiobookModel, upTo position: TimeInterval) async throws -> Recap {
        guard canWrite else { throw RecapFailure.unavailable }
        let id = audiobook.id
        let book = RecapBook(title: audiobook.title ?? AudiobookModel.unknownTitle, author: audiobook.author)
        var told = RecapPlan.told(Self.heard(in: audiobook), in: notes(for: id)).map(\.text)
        if let stretch = RecapPlan.stretch(of: Self.chapters(of: audiobook), upTo: position), let audio = audio(audiobook) {
            // Without it the recap ends with the last whole chapter: still true, a little early.
            if let hear = try? await openEar(audio, false),
               let text = try? await note(on: stretch, of: book, hearing: hear).text, !text.isEmpty {
                told.append(text)
            }
            try Task.checkCancellation()
        }
        guard !told.isEmpty else { throw RecapFailure.unwritable }
        let fixes = fixes(for: id)
        guard let mind = mind() else { throw RecapFailure.unavailable }
        let text = try await mind.recap(of: told.map { fixes.applied(to: $0) }, in: book)
        let recap = Recap(
            sentences: RecapText.spoken(text), position: position, language: Self.language, writer: mind.writer.rawValue
        )
        guard !recap.sentences.isEmpty else { throw RecapFailure.unwritable }
        // The audiobook may have left the Library meanwhile, and its recap with it.
        try Task.checkCancellation()
        guard isInLibrary(id) else { throw CancellationError() }
        keep(recap, of: id)
        return recap
    }

    /// The recap for a play nobody waits on: ending where the listener is, or in the same chapter.
    func recapAtOnce(of audiobook: AudiobookModel) -> Recap? {
        guard isDue(audiobook), let kept = keptRecap(of: audiobook.id) else { return nil }
        let position = audiobook.latestPosition
        if kept.isCurrent(at: position) { return kept }
        guard let chapter = audiobook.sortedChapters.current(at: position) else { return nil }
        return (chapter.startTime - 5...position).contains(kept.position) ? kept : nil
    }

    // MARK: Files

    private func file(of audiobookID: UUID) -> URL { files.appending(path: "\(audiobookID.uuidString).json") }

    private func keptRecap(of audiobookID: UUID) -> Recap? {
        guard let data = try? Data(contentsOf: file(of: audiobookID)),
              var recap = try? JSONDecoder().decode(Recap.self, from: data),
              // The app changed language since.
              recap.language == Self.language else { return nil }
        let fixes = fixes(for: audiobookID)
        recap.sentences = recap.sentences.map { fixes.applied(to: $0) }
        return recap
    }

    private func keep(_ recap: Recap, of audiobookID: UUID) {
        ready[audiobookID] = recap
        do {
            try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            try JSONEncoder().encode(recap).write(to: file(of: audiobookID), options: .atomic)
        } catch {
            Log.transcription.error("The recap was not kept: \(error.localizedDescription)")
        }
    }

    /// The audiobook left the Library.
    func forget(_ audiobookID: UUID) {
        stop(about: audiobookID)
        ready[audiobookID] = nil
        try? FileManager.default.removeItem(at: file(of: audiobookID))
    }
}
