import LibraryModels
import SwiftUI

/// The transcript of what is being heard: the window under the playhead, transcribed or read back from
/// the cache, and the next one once playback gets there.
///
/// It polls the position every couple of seconds rather than observing it: the lines watch the clock
/// themselves (`TranscriptSyncView`).
@MainActor
@Observable
final class ChapterTranscript {
    /// Everything one load depends on, frozen when it starts: the window, the offset and whether to skip
    /// the cache. A result is grouped with the offset it was requested under, never with whatever the
    /// player is on when it completes.
    struct Load: Equatable {
        var request: TranscriptionRequest?
        var bypassCache = false
        var generation = 0
    }

    let audiobook: AudiobookModel
    private(set) var current = Load()
    private(set) var result: TranscriptionResult?
    private(set) var failed = false
    /// The window is streamed from the server, which the recogniser cannot read.
    private(set) var isStreamed = false
    /// The player has nothing to transcribe, and nothing is on its way: the audiobook did not open.
    private(set) var isMissing = false
    private var errorMessage: String?
    /// False while the listener has scrolled away from the line being spoken. The list then stays put,
    /// and so does the window: swapping it would replace the text being read.
    var followsPlayback = true { didSet { if followsPlayback { updateRequest() } } }
    /// The chapter under the playhead, refreshed with the window: a window is not a chapter, so a long
    /// chapter two would otherwise be titled from the track (chapter one).
    private(set) var chapter: ChapterModel?

    /// Grouped once per transcript.
    private var grouped: [TranscriptSentence] = [] { didSet { correct() } }
    /// The same, with the names put right, by the listener or as the notes write them.
    private var corrected: [TranscriptSentence] = []
    private var fixes: [NameFix] = []
    /// What the notes were when the names were last put right.
    @ObservationIgnored private var revision = -1
    private let notes = ChapterNotes.shared
    private let audio = GlobalAudioManager.shared
    private let manager = SpeechTranscriptionManager.shared

    init(of audiobook: AudiobookModel) { self.audiobook = audiobook }

    var request: TranscriptionRequest? { current.request }
    var isLoaded: Bool { result != nil }
    /// Why there is nothing to read, once nothing more is on its way.
    var problem: String? {
        if failed { return errorMessage }
        if isMissing { return NSLocalizedString("This audiobook could not be opened.", comment: "Transcript: why there is no text") }
        guard isLoaded else { return nil }
        return text.isEmpty
            ? NSLocalizedString("No words were recognized in this part.", comment: "Transcript: why there is no text")
            : NSLocalizedString(
                "This text was written before it could follow the voice. Try again to have it written anew.",
                comment: "Reading along: the chapter was transcribed by an older version"
            )
    }
    var text: String { fixes.applied(to: result?.text ?? live?.text ?? "") }

    /// The partial transcript of this window while it is still being recognised.
    private var live: SpeechTranscriptionManager.LiveTranscript? {
        guard let live = manager.live, live.request == request else { return nil }
        return live
    }

    /// Word timings grouped into sentences, on the player's timeline. Empty for a transcript cached
    /// before timings were stored.
    var sentences: [TranscriptSentence] {
        isLoaded
            ? corrected
            : TranscriptSentence.group(live?.segments ?? [], offset: request?.trackStart ?? 0).map { $0.applying(fixes) }
    }

    private func correct() {
        revision = notes.revision
        let fixes = notes.fixes(for: audiobook.id, heardIn: grouped.map(\.text))
        if fixes != self.fixes { self.fixes = fixes }
        let sentences = fixes.isEmpty ? grouped : grouped.map { $0.applying(fixes) }
        if sentences != corrected { corrected = sentences }
    }

    var title: String {
        if let chapter { return chapter.displayTitle }
        guard let request else {
            return NSLocalizedString("Transcription", comment: "Default chapter title for transcription")
        }
        return request.title ?? ChapterModel.displayTitle(nil, number: request.trackIndex + 1)
    }

    // MARK: Windows

    /// Moves to the window under the playhead whenever playback leaves the current one.
    func followPlayhead() async {
        while !Task.isCancelled {
            if followsPlayback || request == nil { updateRequest() }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func updateRequest() {
        if notes.revision != revision { correct() }
        let time = audio.getCurrentTime()
        let now = audiobook.sortedChapters.current(at: time)
        if now?.id != chapter?.id { chapter = now }
        let language = TranscriptionRequest.storedLanguage(for: audiobook.id)
        let next = makeRequest(at: time, language: language)
        isMissing = next == nil && request == nil && !audio.isLoading
        guard let next else { return }
        // Same window, unless its audio moved: a streamed book that finished downloading.
        if let request, request.contains(bookTime: time), request.language == language, request.url == next.url { return }
        current = Load(request: next)
    }

    private func makeRequest(at time: TimeInterval, language: String?) -> TranscriptionRequest? {
        TranscriptionRequest.make(
            audiobookID: audiobook.id,
            chapters: audiobook.sortedChapters,
            tracks: audio.player?.tracks ?? [],
            time: time,
            language: language
        )
    }

    // MARK: Loading

    func load(_ key: Load) async {
        guard !Task.isCancelled, key == current else { return }
        result = nil
        grouped = []
        // A new window has no place to keep, and the pill that resumes following lives in the list this
        // just emptied.
        if !followsPlayback { followsPlayback = true }
        failed = false
        errorMessage = nil
        isStreamed = false
        guard let request = key.request else { return }

        do {
            let result = try await manager.transcribe(request, bypassCache: key.bypassCache)
            // Cache reads can finish successfully after cancellation. Only the current load may publish
            // text or start prefetching another window.
            guard !Task.isCancelled, key == current else { return }
            grouped = TranscriptSentence.group(result.segments, offset: request.trackStart)
            self.result = result

            // Warm the next window while this one is read, so crossing into it finds a cache hit.
            if let next = makeRequest(at: request.bookRange.upperBound + 0.5, language: request.language), next != request {
                _ = try? await manager.transcribe(next)
            }
        } catch is CancellationError {
            return
        } catch TranscriptionError.streamed {
            guard !Task.isCancelled, key == current else { return }
            isStreamed = true
        } catch {
            guard !Task.isCancelled, key == current else { return }
            errorMessage = error.localizedDescription
            failed = true
        }
    }

    func retry() {
        if request == nil { updateRequest() } else { current.generation += 1 }
    }

    /// "Transcribe again" has to skip the cache the first run wrote.
    func refresh() {
        current = Load(request: request, bypassCache: true, generation: current.generation + 1)
    }
}

extension View {
    /// Loads `transcript` and keeps it with playback while this is on screen. Cancelled and restarted
    /// whenever its window changes, so a stale load never delivers into a newer one.
    func follows(_ transcript: ChapterTranscript) -> some View {
        task(id: transcript.current) { await transcript.load(transcript.current) }
            .task { await transcript.followPlayhead() }
    }
}
