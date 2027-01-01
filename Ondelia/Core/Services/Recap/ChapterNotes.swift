import Foundation
import LibraryModels
import Observation
import SwiftData
import UIKit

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
        /// The chapters written, of `total`, and those heard before that.
        var done = 0
        var heard = 0.0
        let total: Int
        /// What is made of the notes once they are all there.
        var isFinishing = false

        /// Half of the work is hearing them.
        var fraction: Double {
            isFinishing ? 0.95 : 0.95 * (Double(done) + max(heard, Double(done))) / Double(2 * max(total, 1))
        }
    }

    typealias Ear = @MainActor (Range<TimeInterval>) async throws -> String

    /// The notes being written, all of one audiobook.
    var progress: Progress? { didSet { if working?.isShown == true { activity.update() } } }
    /// Why the last notes the listener asked for stopped short.
    private(set) var problem: RecapFailure?
    /// The recaps ready to be played, by audiobook. See `+Recap`.
    var ready: [UUID: Recap] = [:]
    /// The recaps being written, as far as they are: what there is can be said already.
    var drafts: [UUID: Recap] = [:]
    /// The same, told from the start. See `+Story`.
    var stories: [UUID: Recap] = [:]
    var storyDrafts: [UUID: Recap] = [:]
    /// The last five minutes. See `+Lately`.
    var lately: [UUID: Recap] = [:]
    var latelyDrafts: [UUID: Recap] = [:]
    /// Who is in them. See `+People`.
    var people: [UUID: [RecapPerson]] = [:]

    /// What it left open. See `+Plot`.
    var ledgers: [UUID: PlotLedger] = [:]

    /// Who writes, as the listener chose. Nil when nobody can.
    @ObservationIgnored var mind: @MainActor () -> (any RecapMind)? = { ChapterNotes.defaultMind }
    @ObservationIgnored var audio: @MainActor (AudiobookModel) -> RecapAudio? = { RecapAudio.of($0) }
    @ObservationIgnored var openEar: @MainActor (RecapAudio, Bool) async throws -> Ear = { audio, downloads in
        let ear = try await RecapEar(audio, downloads: downloads)
        return { try await ear.hear($0) }
    }
    /// Whether the listener wants summaries at all. Off, nothing is heard, written or sent.
    @ObservationIgnored var isOn: @MainActor () -> Bool = { RecapPlan.days > 0 }
    @ObservationIgnored let store: SwiftDataController
    @ObservationIgnored let files: URL
    nonisolated static let folder = URL.cachesDirectory.appending(path: "Recaps")
    @ObservationIgnored var isInBackground: @MainActor () -> Bool = { UIApplication.shared.applicationState == .background }
    @ObservationIgnored var making: [UUID: Task<Recap, any Error>] = [:]
    @ObservationIgnored var telling: [UUID: Task<Recap, any Error>] = [:]
    @ObservationIgnored var catchingUp: [UUID: Task<Recap, any Error>] = [:]
    @ObservationIgnored var meeting: [UUID: Task<Void, any Error>] = [:]
    @ObservationIgnored var following: [UUID: Task<Void, any Error>] = [:]
    /// The question being answered. See `RecapQuestions`.
    @ObservationIgnored var asking: [UUID: Task<Void, Never>] = [:]

    /// How many of the last chapters are written down unasked: one may have been skipped on a hot device,
    /// or heard before there were notes.
    static let caughtUp = 3

    struct Job {
        let audiobookID: UUID
        let book: RecapBook
        let audio: RecapAudio
        let chapters: [RecapChapter]
        let isAsked: Bool

        /// In the Dynamic Island: long enough for the listener to go and do something else.
        var isShown: Bool { isAsked && chapters.count > 1 }
    }

    @ObservationIgnored private var waiting: [Job] = []
    @ObservationIgnored private var runner: Task<Void, Never>?
    @ObservationIgnored private var current: Task<RecapFailure?, Never>?
    @ObservationIgnored private var working: Job?
    /// The system took back the time it gave the app in the background, or something failed there.
    @ObservationIgnored var hasSlept = false
    @ObservationIgnored private lazy var activity = ContinuedActivity("recap") { [unowned self] in
        activityContent
    } ended: { [unowned self] isStop in
        if isStop { stop() } else { hasSlept = true }
    }
    /// Hears what was just played. See `played(_:to:)`.
    @ObservationIgnored var listening: Task<Void, Never>?
    @ObservationIgnored var listenedTo: TimeInterval?
    /// The part being played of an audiobook without chapters, and how far.
    @ObservationIgnored var reached: (audiobookID: UUID, part: Int, position: TimeInterval)?
    /// Raised when a record changes: the views that show them read them again.
    var revision = 0
    /// What was read from the store since then: a page asks several times each time it is drawn.
    @ObservationIgnored var known = Known()

    struct Known {
        var revision = -1
        var context: ObjectIdentifier?
        var notes: [UUID: [ChapterNote]] = [:]
        var fixes: [UUID: [NameFix]] = [:]
        var names: [UUID: StoryNames] = [:]
    }

    init(store: SwiftDataController = .shared, files: URL = ChapterNotes.folder) {
        self.store = store
        self.files = files
    }

    /// Unit tests play audiobooks all the time; none of them should start a model.
    private static var defaultMind: (any RecapMind)? {
        guard !CreditsDetector.isUnderTest, RecapPlan.days > 0 else { return nil }
        if ChatGPTAccount.shared.answers(for: .recap) { return ChatGPTRecapMind() }
        return DeviceRecapMind.isAvailable ? DeviceRecapMind() : nil
    }

    var canWrite: Bool { mind() != nil }

    var context: ModelContext? { store.isLoaded ? store.context : nil }

    /// Another device wrote some.
    func reload() { revision += 1 }

    // MARK: - Asking for notes

    /// Whether notes on `audiobookID` are being written or about to be.
    func isWriting(about audiobookID: UUID) -> Bool {
        progress?.audiobookID == audiobookID || waiting.contains { $0.audiobookID == audiobookID }
    }

    /// Whether the listener asked for them.
    func isPreparing(_ audiobookID: UUID) -> Bool {
        _ = progress
        return (waiting + [working].compactMap(\.self)).contains { $0.isAsked && $0.audiobookID == audiobookID }
    }

    /// The listener wants notes on everything they heard.
    func prepare(_ audiobook: AudiobookModel) {
        write(unwritten(in: audiobook), about: audiobook, isAsked: true)
    }

    /// One more try at a chapter that got no note.
    func retry(_ chapter: RecapChapter, of audiobook: AudiobookModel) {
        write([chapter], about: audiobook, isAsked: true)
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

    /// Hears and writes nothing more, about any audiobook. What there is stays.
    func stop() {
        var underWay = Set(waiting.map(\.audiobookID))
        if let working { underWay.insert(working.audiobookID) }
        for ids in [
            Set(making.keys), Set(telling.keys), Set(catchingUp.keys), Set(meeting.keys), Set(following.keys), Set(asking.keys)
        ] { underWay.formUnion(ids) }
        for id in underWay { stop(about: id) }
        listening?.cancel()
    }

    /// Writes nothing more about one audiobook.
    func stop(about audiobookID: UUID) {
        waiting.removeAll { $0.audiobookID == audiobookID }
        if progress?.audiobookID == audiobookID { current?.cancel() }
        making[audiobookID]?.cancel()
        telling[audiobookID]?.cancel()
        catchingUp[audiobookID]?.cancel()
        meeting[audiobookID]?.cancel()
        following[audiobookID]?.cancel()
        asking[audiobookID]?.cancel()
        listening?.cancel()
    }

    private func write(_ chapters: [RecapChapter], about audiobook: AudiobookModel, isAsked: Bool) {
        let id = audiobook.id
        guard !chapters.isEmpty, isAsked || !isWriting(about: id) && CreditsDetector.deviceIsWilling,
              let audio = audio(audiobook) else { return }
        if isAsked {
            guard !isPreparing(id) else { return }
            // What the listener asks for holds what was being done unasked.
            waiting.removeAll { $0.audiobookID == id }
            if working?.audiobookID == id { current?.cancel() }
        }
        let job = Job(
            audiobookID: audiobook.id,
            book: RecapBook(of: audiobook),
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
                working = next
                progress = Progress(audiobookID: next.audiobookID, total: next.chapters.count)
                if next.isShown { activity.request() }
                let job = Task { await complete(next) }
                current = job
                let failure = await job.value
                if next.isAsked { problem = failure }
                if next.isShown { activity.finish(success: failure == nil && !job.isCancelled) }
                (working, progress) = (nil, nil)
            }
            (current, runner) = (nil, nil)
        }
    }

    /// What the listener asked for goes on when the app is back on screen, if it was cut short out of sight.
    private func complete(_ job: Job) async -> RecapFailure? {
        hasSlept = false
        while true {
            let failure = await run(job)
            guard failure != nil else { break }
            guard job.isAsked, isInBackground() || hasSlept else { return failure }
            while isInBackground() {
                do { try await Task.sleep(for: .seconds(1)) } catch { return nil }
            }
            hasSlept = false
        }
        if job.isShown, !Task.isCancelled { await finish(job.audiobookID) }
        return nil
    }

    /// The page opens on all there is to read.
    private func finish(_ audiobookID: UUID) async {
        guard let audiobook = audiobook(audiobookID) else { return }
        progress?.isFinishing = true
        _ = try? await story(of: audiobook)
        guard !Task.isCancelled, isInLibrary(audiobookID) else { return }
        try? await meetPeople(of: audiobook)
        guard !Task.isCancelled, isInLibrary(audiobookID) else { return }
        try? await followPlot(of: audiobook)
    }

    private var activityContent: ContinuedActivity.Content? {
        guard let working, let progress else { return nil }
        return .init(
            title: working.book.title,
            subtitle: working.book.unit.activity(min(progress.done + 1, progress.total), of: progress.total),
            done: Int64(progress.fraction * 1_000), total: 1_000
        )
    }
}
