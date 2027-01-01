import Foundation
import LibraryModels

// MARK: - The plotlines
extension ChapterNotes {
    /// What the story left open and what it answered, as far as the listener is.
    func plotlines(of audiobook: AudiobookModel) -> [Plotline] {
        guard let ledger = ledgers[audiobook.id] else { return [] }
        let last = Self.heard(in: audiobook).last?.number ?? 0
        let fixes = fixes(for: audiobook.id)
        return ledger.plotlines.compactMap { $0.upTo(last)?.fixed(by: fixes) }
    }

    /// Whether the listener has not seen this yet. Nothing is new to who looks for the first time.
    func isNew(_ step: Plotline.Step, of audiobookID: UUID) -> Bool {
        guard let seen = ledgers[audiobookID]?.seen, seen > 0 else { return false }
        return step.readTo > seen
    }

    /// The listener looked at them.
    func sawPlot(of audiobookID: UUID) {
        guard var ledger = ledgers[audiobookID], ledger.lastChapter > ledger.seen else { return }
        ledger.seen = ledger.lastChapter
        ledgers[audiobookID] = ledger
        // Gone back, the one kept knows more, and was seen further.
        if let kept = keptPlot(of: audiobookID), kept.count <= ledger.count { keep(ledger, as: .plot, of: audiobookID) }
    }

    /// Those found before, with nothing asked of anybody.
    func findPlot(of audiobook: AudiobookModel) {
        guard ledgers[audiobook.id] == nil, let kept = keptPlot(of: audiobook.id) else { return }
        ledgers[audiobook.id] = kept.matching(RecapPlan.written(Self.heard(in: audiobook), in: notes(for: audiobook.id)))
    }

    /// Reads the notes they were not looked for in yet. Those known already stay in sight meanwhile.
    func followPlot(of audiobook: AudiobookModel) async throws {
        let id = audiobook.id
        let task = following[id] ?? Task {
            defer { following[id] = nil }
            try await readPlot(of: audiobook)
        }
        following[id] = task
        try await task.value
    }

    private func readPlot(of audiobook: AudiobookModel) async throws {
        let id = audiobook.id
        let notes = RecapPlan.written(Self.heard(in: audiobook), in: notes(for: id))
        let kept = keptPlot(of: id)
        // Gone back, the listener gets there again: what comes after is kept, and what is read meanwhile is not.
        let isBack = kept?.goesFurther(than: notes) ?? false
        var ledger = (kept ?? PlotLedger(language: Self.language)).matching(notes)
        if let shown = ledgers[id], shown.language == Self.language, shown.matching(notes) == shown, shown.count > ledger.count {
            ledger = shown
        }
        ledgers[id] = ledger
        let rest = Array(notes.dropFirst(ledger.count))
        guard !rest.isEmpty else { return }
        guard let mind = mind() else { throw RecapFailure.unavailable }
        let book = RecapBook(of: audiobook)
        for batch in PlotLedger.batches(of: rest, room: mind.room / 2) {
            try await read(batch, into: &ledger, of: book, by: mind, in: id, isKept: !isBack)
        }
    }

    /// What cannot be told of several chapters at once is tried with fewer, down to one, which is then left out. What was
    /// read is there at once, whatever becomes of the rest.
    private func read(
        _ batch: [PlotLedger.Note], into ledger: inout PlotLedger, of book: RecapBook, by mind: any RecapMind, in id: UUID,
        isKept: Bool
    ) async throws {
        let fixes = fixes(for: id)
        let notes = batch.map { (number: $0.number, text: fixes.applied(to: $0.text)) }
        var text = ""
        do {
            text = try await mind.answer(mind.plot(in: notes, after: ledger, of: book), soFar: nil)
            // Prose, not lines nor "none": with fewer chapters it may do as it is told.
            if text.count > 40, !text.contains("|") { throw RecapFailure.unwritable }
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as RecapFailure where failure.isPassing {
            throw failure
        } catch where batch.count > 1 {
            let half = batch.count / 2
            try await read(Array(batch[..<half]), into: &ledger, of: book, by: mind, in: id, isKept: isKept)
            return try await read(Array(batch[half...]), into: &ledger, of: book, by: mind, in: id, isKept: isKept)
        } catch {
            Log.transcription.debug("📝 ChapterNotes: No plotline from a chapter: \(error)")
        }
        // "Vance poisons Orlo": whoever the step is about comes first.
        let names = await RecapNames.words(ofNamesIn: text.split { $0.isNewline || $0 == "|" }.map(String.init))
        try Task.checkCancellation()
        guard isInLibrary(id) else { throw CancellationError() }
        let last = notes.last?.number ?? 0
        let told = RecapPlan.written(audiobook(id).map(Self.chapters(of:)) ?? [], in: self.notes(for: id)).prefix { $0.number <= last }
        let known = RecapText.words(in: fixes.applied(to: told.map(\.text).joined(separator: " ")) + " " + book.line, from: 2)
        ledger.read(text, of: notes, raw: batch.map(\.text), known: known, names: names)
        // The listener may have looked at the others meanwhile.
        ledger.seen = max(ledger.seen, ledgers[id]?.seen ?? 0)
        ledgers[id] = ledger
        if isKept { keep(ledger, as: .plot, of: id) }
    }

    private func keptPlot(of audiobookID: UUID) -> PlotLedger? {
        guard let ledger: PlotLedger = kept(.plot, of: audiobookID), ledger.language == Self.language else { return nil }
        return ledger
    }
}
