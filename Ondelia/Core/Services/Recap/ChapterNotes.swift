import Foundation
import LibraryModels
import Observation
import SwiftData

/// Keeps a few lines about each chapter heard: what a recap is made of, and a page to read.
///
/// A chapter is written down when it ends, while the audiobook plays on; those heard before are done in
/// one go when the listener asks. One audiobook at a time. The records are `ChapterNoteModel` and
/// `NameFixModel`; nothing outside this type touches them.
@MainActor
@Observable
final class ChapterNotes {
    static let shared = ChapterNotes()

    struct Progress: Equatable {
        let audiobookID: UUID
        var done = 0
        let total: Int
    }

    typealias Ear = @MainActor (Range<TimeInterval>) async throws -> String

    /// The notes being written, all of one audiobook.
    private(set) var progress: Progress?
    /// Why the last notes the listener asked for stopped short.
    private(set) var problem: RecapFailure?
    /// The recaps ready to be played, by audiobook. See `+Recap`.
    var ready: [UUID: Recap] = [:]

    /// Who writes, as the listener chose. Nil when nobody can.
    @ObservationIgnored var mind: @MainActor () -> (any RecapMind)? = { ChapterNotes.defaultMind }
    @ObservationIgnored var audio: @MainActor (AudiobookModel) -> RecapAudio? = { RecapAudio.of($0) }
    @ObservationIgnored var openEar: @MainActor (RecapAudio, Bool) async throws -> Ear = { audio, downloads in
        let ear = try await RecapEar(audio, downloads: downloads)
        return { try await ear.hear($0) }
    }
    @ObservationIgnored let store: SwiftDataController
    @ObservationIgnored let files: URL
    @ObservationIgnored var making: [UUID: Task<Recap, any Error>] = [:]

    /// How many of the last chapters are written down unasked: one may have been skipped on a hot device,
    /// or heard before there were notes.
    private static let caughtUp = 3

    private struct Job {
        let audiobookID: UUID
        let book: RecapBook
        let audio: RecapAudio
        let chapters: [RecapChapter]
        let isAsked: Bool
    }

    @ObservationIgnored private var waiting: [Job] = []
    @ObservationIgnored private var runner: Task<Void, Never>?
    @ObservationIgnored private var current: Task<RecapFailure?, Never>?
    /// Raised when a record changes: the views that show them read them again.
    private var revision = 0

    init(store: SwiftDataController = .shared, files: URL = .cachesDirectory.appending(path: "Recaps")) {
        self.store = store
        self.files = files
    }

    /// Unit tests play audiobooks all the time; none of them should start a model.
    private static var defaultMind: (any RecapMind)? {
        guard !CreditsDetector.isUnderTest else { return nil }
        if ChatGPTAccount.shared.answers(for: .recap) { return ChatGPTRecapMind() }
        return DeviceRecapMind.isAvailable ? DeviceRecapMind() : nil
    }

    var canWrite: Bool { mind() != nil }

    // MARK: - Reading

    private var context: ModelContext? { store.isLoaded ? store.context : nil }

    /// Another device wrote some.
    func reload() { revision += 1 }

    func notes(for audiobookID: UUID) -> [ChapterNote] {
        _ = revision
        return records(for: audiobookID).map {
            ChapterNote(
                range: $0.start..<max($0.start, $0.end), text: $0.text, writer: $0.writer, version: $0.writerVersion,
                writtenAt: $0.writtenAt
            )
        }
    }

    private func records(for audiobookID: UUID) -> [ChapterNoteModel] {
        (try? context?.fetch(FetchDescriptor<ChapterNoteModel>(predicate: #Predicate { $0.audiobookID == audiobookID }))) ?? []
    }

    static func chapters(of audiobook: AudiobookModel) -> [RecapChapter] {
        audiobook.sortedChapters.enumerated().map { index, chapter in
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

    // MARK: - Names

    func fixes(for audiobookID: UUID) -> [NameFix] {
        _ = revision
        let records = try? context?.fetch(FetchDescriptor<NameFixModel>(
            predicate: #Predicate { $0.audiobookID == audiobookID }, sortBy: [SortDescriptor(\.fixedAt)]
        ))
        return (records ?? []).map { NameFix(heard: $0.heard, written: $0.written) }
    }

    /// Puts `heard` right in every note of the audiobook, those to come included.
    func fix(_ heard: String, as written: String, in audiobookID: UUID) {
        let heard = heard.trimmingCharacters(in: .whitespaces)
        let written = written.trimmingCharacters(in: .whitespaces)
        guard !heard.isEmpty, !written.isEmpty, heard != written, let context else { return }
        context.insert(NameFixModel(audiobookID: audiobookID, heard: heard, written: written))
        store.save()
        if let sentences = ready[audiobookID]?.sentences {
            ready[audiobookID]?.sentences = sentences.map { [NameFix(heard: heard, written: written)].applied(to: $0) }
        }
        revision += 1
    }

    // MARK: - Asking for notes

    /// Whether notes on `audiobookID` are being written or about to be.
    func isWriting(about audiobookID: UUID) -> Bool {
        progress?.audiobookID == audiobookID || waiting.contains { $0.audiobookID == audiobookID }
    }

    /// Playback went into another chapter by itself: the one behind has a note to write, and a recap that
    /// starts by itself has to be there before it is wanted.
    func chapterEnded(in audiobook: AudiobookModel) {
        guard RecapPlan.days > 0, canWrite else { return }
        let id = audiobook.id
        Task {
            await catchUp(on: audiobook)
            if RecapPlan.startsAlone, isInLibrary(id) { _ = try? await recap(of: audiobook) }
        }
    }

    /// The listener wants notes on everything they heard.
    func prepare(_ audiobook: AudiobookModel) {
        write(unwritten(in: audiobook), about: audiobook, isAsked: true)
    }

    /// The last chapters heard. Returns once they are written, or cannot be. The audiobook may have left the Library
    /// by then: nothing can be read from it before that is checked.
    func catchUp(on audiobook: AudiobookModel) async {
        let id = audiobook.id
        let missing = missingLately(in: audiobook)
        guard !missing.isEmpty else { return }
        write(missing, about: audiobook, isAsked: false)
        while isWriting(about: id), isInLibrary(id), !missingLately(in: audiobook).isEmpty {
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
        }
    }

    private func missingLately(in audiobook: AudiobookModel) -> [RecapChapter] {
        let recent = Self.heard(in: audiobook).suffix(Self.caughtUp)
        return unwritten(in: audiobook).filter { recent.contains($0) }
    }

    func stop() {
        waiting = []
        current?.cancel()
    }

    /// Writes nothing more about one audiobook.
    func stop(about audiobookID: UUID) {
        waiting.removeAll { $0.audiobookID == audiobookID }
        if progress?.audiobookID == audiobookID { current?.cancel() }
        making[audiobookID]?.cancel()
    }

    private func write(_ chapters: [RecapChapter], about audiobook: AudiobookModel, isAsked: Bool) {
        guard !chapters.isEmpty, !isWriting(about: audiobook.id), isAsked || CreditsDetector.deviceIsWilling,
              let audio = audio(audiobook) else { return }
        let job = Job(
            audiobookID: audiobook.id,
            book: RecapBook(title: audiobook.title ?? AudiobookModel.unknownTitle, author: audiobook.author),
            audio: audio,
            // The last ones first: they are what the next recap is about.
            chapters: chapters.reversed(),
            isAsked: isAsked
        )
        if isAsked { problem = nil }
        waiting.append(job)
        guard runner == nil else { return }
        runner = Task {
            while !waiting.isEmpty {
                let next = waiting.removeFirst()
                progress = Progress(audiobookID: next.audiobookID, total: next.chapters.count)
                let job = Task { await run(next) }
                current = job
                let failure = await job.value
                if next.isAsked { problem = failure }
                progress = nil
            }
            (current, runner) = (nil, nil)
        }
    }

    // MARK: - Writing

    /// Returns why it stopped before the end, if it did.
    private func run(_ job: Job) async -> RecapFailure? {
        do {
            let hear = try await openEar(job.audio, job.isAsked)
            for chapter in job.chapters {
                try Task.checkCancellation()
                guard job.isAsked || CreditsDetector.deviceIsWilling, isInLibrary(job.audiobookID) else { return nil }
                let (text, mind) = try await note(on: chapter, of: job.book, hearing: hear)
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

    /// The note, and who wrote it. Empty when this chapter cannot have one, whoever asks. Throws what may work
    /// another time.
    ///
    /// Hearing a chapter takes a while, so who writes is asked after it: the listener may have chosen this device
    /// over their ChatGPT since.
    func note(
        on chapter: RecapChapter, of book: RecapBook, hearing hear: Ear
    ) async throws -> (text: String, mind: any RecapMind) {
        guard canWrite else { throw RecapFailure.unavailable }
        let transcript = try await hear(chapter.range)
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

    private func keep(_ text: String, of chapter: RecapChapter, in audiobookID: UUID, by mind: any RecapMind) {
        guard let context else { return }
        for record in records(for: audiobookID)
        where ChapterNote(range: record.start..<max(record.start, record.end), text: "").covers(chapter) {
            context.delete(record)
        }
        context.insert(ChapterNoteModel(
            audiobookID: audiobookID, start: chapter.range.lowerBound, end: chapter.range.upperBound, text: text,
            language: Self.language, writer: mind.writer, writerVersion: mind.version
        ))
        store.save()
        revision += 1
    }

    func isInLibrary(_ audiobookID: UUID) -> Bool {
        var descriptor = FetchDescriptor<AudiobookModel>(predicate: #Predicate { $0.id == audiobookID })
        descriptor.fetchLimit = 1
        return ((try? context?.fetchCount(descriptor)) ?? 0) > 0
    }

    /// The language of the app, which notes and recaps are written and read in.
    static var language: String { Bundle.main.preferredLocalizations.first ?? "en" }
}
