import Foundation
import LibraryModels

// MARK: - The recap
//
// Made from the notes on the last chapters, then from the part of the one under way that was heard, so it
// ends where the listener stopped. That part is heard and written while the voice says the rest. Kept in a file
// on this device: a play from the lock screen cannot wait for one to be written.
extension ChapterNotes {
    /// Whether to offer "Previously…" for `audiobook` now.
    func offersRecap(of audiobook: AudiobookModel) -> Bool {
        isDue(audiobook) && hasStory(of: audiobook)
    }

    /// Whether there is something to tell, or could be once it is prepared.
    func hasStory(of audiobook: AudiobookModel) -> Bool {
        ready[audiobook.id] != nil || !unwritten(in: audiobook).isEmpty
            || !RecapPlan.told(Self.heard(in: audiobook), in: notes(for: audiobook.id)).isEmpty
    }

    /// Whether there is or could be a summary of `audiobook`, wherever the listener is in it.
    func canTell(about audiobook: AudiobookModel) -> Bool {
        canWrite && audio(audiobook) != nil || !notes(for: audiobook.id).isEmpty
    }

    /// Whether the story can be told and asked about, now or in a moment.
    func hasNotes(on audiobook: AudiobookModel) -> Bool {
        told(.brief, of: audiobook) != nil || isUpToDate(on: audiobook) || isCatchingUp(on: audiobook)
    }

    /// The listener is there: the notes go up to where they are.
    func getReady(on audiobook: AudiobookModel) async {
        mind()?.warmUp()
        guard !isUpToDate(on: audiobook), !isPreparing(audiobook.id) else { return }
        await catchUp(on: audiobook)
    }

    /// Too little was heard: nothing went wrong.
    func isTooSoon(for length: RecapLength, in audiobook: AudiobookModel) -> Bool {
        let position = audiobook.latestPosition
        guard length != .lately else { return position < Self.soonest }
        return Self.heard(in: audiobook).isEmpty && RecapPlan.stretch(of: Self.chapters(of: audiobook), upTo: position) == nil
    }

    private func isDue(_ audiobook: AudiobookModel) -> Bool {
        !audiobook.isFinished && audiobook.currentPosition > 0
            && RecapPlan.isDue(lastPlayed: audiobook.lastPlayed, days: RecapPlan.days)
    }

    /// Gets a recap ready if one is due: the audiobook's page is open, or the app is.
    func prepareRecap(of audiobook: AudiobookModel) async {
        guard isDue(audiobook) else { return }
        let id = audiobook.id
        findKept(of: audiobook)
        guard canWrite else { return }
        await catchUp(on: audiobook)
        guard !Task.isCancelled, isInLibrary(id), isUpToDate(on: audiobook), offersRecap(of: audiobook) else { return }
        _ = try? await recap(of: audiobook)
    }

    /// The recap written before, when it still ends where the listener is.
    func findKept(of audiobook: AudiobookModel) {
        if let known = ready[audiobook.id], Self.isNumbered(known, as: audiobook) { return }
        guard let kept = keptRecap(of: audiobook), kept.isCurrent(at: audiobook.latestPosition) else { return }
        ready[audiobook.id] = kept
    }

    /// Whether its numbers are those of what the audiobook is told in now: a download can bring chapters to one that
    /// had none.
    static func isNumbered(_ recap: Recap, as audiobook: AudiobookModel) -> Bool {
        recap.chapters.isEmpty || recap.unit ?? .chapter == unit(of: audiobook)
    }

    /// The recap that ends where the listener is, written now if need be. Unasked, it is written again after each
    /// chapter: it reads less of the text then.
    func recap(of audiobook: AudiobookModel, isAsked: Bool = true) async throws -> Recap {
        let id = audiobook.id
        while true {
            let position = audiobook.latestPosition
            if let kept = keptRecap(of: audiobook), kept.isCurrent(at: position) {
                if ready[id] == nil { ready[id] = kept }
                return kept
            }
            // One at a time for each audiobook, whoever asks.
            let task = making[id] ?? Task {
                defer { making[id] = nil }
                guard isInLibrary(id) else { throw CancellationError() }
                return try await write(audiobook, upTo: position, isAsked: isAsked)
            }
            making[id] = task
            let recap = try await task.value
            try Task.checkCancellation()
            guard isInLibrary(id) else { throw CancellationError() }
            // The listener may have gone back while it was written: it would tell what they are about to hear.
            if !recap.isAhead(of: audiobook.latestPosition), Self.isNumbered(recap, as: audiobook) { return recap }
        }
    }

    private func write(_ audiobook: AudiobookModel, upTo position: TimeInterval, isAsked: Bool) async throws -> Recap {
        guard let mind = mind() else { throw RecapFailure.unavailable }
        let id = audiobook.id
        defer { drafts[id] = nil }
        let book = RecapBook(of: audiobook)
        let fixes = fixes(for: id)
        let told = RecapPlan.told(Self.heard(in: audiobook), in: notes(for: id))
            .map { (number: $0.number, text: fixes.applied(to: $0.text)) }
        let audio = audio(audiobook)
        let stretch = audio == nil ? nil : RecapPlan.stretch(of: Self.chapters(of: audiobook), upTo: position)
        async let heard = words(of: stretch, in: audio)
        if isAsked, mind.textRoom > 0, let audio, !isWriting(about: id), !isInBackground() {
            let numbers = Set(told.map(\.number))
            let missing = await Self.missing(
                in: Self.heard(in: audiobook).filter { numbers.contains($0.number) }, from: HeardWords(of: id, in: files)
            )
            if !missing.isEmpty {
                _ = await heard
                // The last ones first: they matter most.
                await hear(missing.reversed(), in: audio)
            }
        }
        let source = await source(of: told, in: audiobook, room: isAsked ? mind.textRoom : mind.textRoom / 8)

        var recap = Recap(
            sentences: [], position: position, language: Self.language, writer: mind.writer.rawValue, unit: book.unit
        )
        if !told.isEmpty {
            recap = try await tell(told, from: source, of: book, by: mind, in: id, goesOn: stretch != nil, as: recap)
            try Task.checkCancellation()
            drafts[id] = recap
        }
        // Without it the recap ends with the last whole chapter: still true, a little early.
        if let stretch, let words = await heard, let end = try? await note(on: stretch, of: book, from: words) {
            recap.writer = recap.sentences.isEmpty ? end.mind.writer.rawValue : recap.writer
            let sentences = RecapText.spoken(fixes.applied(to: end.text))
            recap.sentences += sentences
            recap.chapters += sentences.map { _ in stretch.number }
        }
        guard !recap.sentences.isEmpty else { throw RecapFailure.unwritable }
        // The audiobook may have left the Library meanwhile, and its recap with it.
        try Task.checkCancellation()
        guard isInLibrary(id) else { throw CancellationError() }
        ready[id] = recap
        keep(recap, as: .recap, of: id)
        return recap
    }

    /// `empty` with the whole chapters in it, and a draft of it as they are written.
    private func tell(
        _ told: [(number: Int, text: String)], from source: RecapSource?, of book: RecapBook, by mind: any RecapMind, in id: UUID,
        goesOn: Bool, as empty: Recap
    ) async throws -> Recap {
        let soFar: RecapMind.SoFar = { [weak self] text in
            guard let self, !Task.isCancelled else { return }
            var draft = drafts[id] ?? empty
            draft.sentences = RecapText.spoken(text, after: draft.sentences, isWhole: false)
            draft.chapters = RecapText.chapters(of: draft.sentences, in: told)
            if !draft.sentences.isEmpty, draft != drafts[id] { drafts[id] = draft }
        }
        let text = try await write(from: source) { source in
            try await mind.answer(mind.question(about: source, in: book, goesOn: goesOn), soFar: soFar)
        } orNotes: { _ in
            try await mind.recap(of: told.map(\.text), in: book, goesOn: goesOn, soFar: soFar)
        }
        var recap = empty
        recap.sentences = RecapText.spoken(text, after: drafts[id]?.sentences ?? [])
        recap.chapters = RecapText.chapters(of: recap.sentences, in: told)
        return recap
    }

    private func words(of stretch: RecapChapter?, in audio: RecapAudio?) async -> String? {
        guard let stretch, let audio else { return nil }
        return try? await openEar(audio, false)(stretch.range)
    }

    /// The recap for a play nobody waits on: ending where the listener is, or in the same chapter.
    func recapAtOnce(of audiobook: AudiobookModel) -> Recap? {
        guard isDue(audiobook), let kept = keptRecap(of: audiobook) else { return nil }
        let position = audiobook.latestPosition
        if kept.isCurrent(at: position) { return kept }
        guard let chapter = Self.chapters(of: audiobook).last(where: { $0.range.lowerBound <= position }) else { return nil }
        return (chapter.range.lowerBound - 5...position).contains(kept.position) ? kept : nil
    }

    // MARK: Files

    /// What is kept in a file of its own for each audiobook.
    enum Kept: String, CaseIterable { case recap = "", story = "-story", people = "-people", plot = "-plot" }

    private func file(_ kept: Kept, of audiobookID: UUID) -> URL {
        files.appending(path: "\(audiobookID.uuidString)\(kept.rawValue).json")
    }

    func kept<Value: Decodable>(_ kept: Kept, of audiobookID: UUID, as type: Value.Type = Value.self) -> Value? {
        (try? Data(contentsOf: file(kept, of: audiobookID))).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    func keep(_ value: some Encodable, as kept: Kept, of audiobookID: UUID) {
        do {
            try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: file(kept, of: audiobookID), options: .atomic)
        } catch {
            Log.transcription.error("The recap was not kept: \(error.localizedDescription)")
        }
    }

    private func keptRecap(of audiobook: AudiobookModel) -> Recap? {
        guard let recap: Recap = kept(.recap, of: audiobook.id),
              // The app changed language since.
              recap.language == Self.language, Self.isNumbered(recap, as: audiobook) else { return nil }
        return recap.fixed(by: fixes(for: audiobook.id))
    }

    /// The audiobook left the Library.
    func forget(_ audiobookID: UUID) {
        stop(about: audiobookID)
        (ready[audiobookID], stories[audiobookID], lately[audiobookID], people[audiobookID]) = (nil, nil, nil, nil)
        ledgers[audiobookID] = nil
        known = Known()
        HeardWords(of: audiobookID, in: files).forget()
        for kept in Kept.allCases { try? FileManager.default.removeItem(at: file(kept, of: audiobookID)) }
    }
}
