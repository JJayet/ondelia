import Foundation
import LibraryModels
import Playback

/// Listens through an audiobook for its opening and closing credits, once.
///
/// Recognition runs dozens of times faster than playback, so the stretches worth hearing (see
/// `CreditsCandidates`) take seconds, and all of them are heard in one go: when the audiobook
/// is imported, or the first time it is played. Starting from the playhead, so the credits
/// playback will meet first are known first. One audiobook at a time.
///
/// Nothing is asked of the listener and nothing is downloaded: an audiobook in a language the
/// device cannot recognise yet, or one that is streamed, is simply not scanned.
///
/// The device always looks by itself first, within seconds. When the listener's ChatGPT detects
/// credits, it is then asked once about all that was heard, and what it says replaces that.
@MainActor
@Observable
final class CreditsDetector {
    static let shared = CreditsDetector()

    /// Raised when the detector would find different spans, so audiobooks are heard again.
    static let version = 1
    /// On unless the listener turned it off.
    static let enabledKey = "playback.detectsCredits"
    /// The most audio heard per audiobook: about two minutes of work on a phone.
    static let cap: TimeInterval = 3 * 60 * 60
    /// An audiobook added this recently is scanned without waiting to be played.
    static let recentImport: TimeInterval = 10 * 60

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// The audiobook being heard now.
    private(set) var scanning: UUID?
    /// How far the scan in flight has got, for the Library to show.
    private(set) var progress: Progress?
    /// Why ChatGPT did not answer for the last audiobook it was asked about: what is known of its
    /// credits comes from this device alone. Until the listener has seen it.
    private(set) var missedAnswer: MissedAnswer?
    @ObservationIgnored private var stopRequested = false
    @ObservationIgnored private var question: Task<[CreditsSpan], any Error>?

    struct MissedAnswer: Equatable {
        let title: String
        let failure: ChatGPTFailure
    }

    struct Progress: Equatable {
        let audiobookID: UUID
        let title: String
        /// Stretches heard, out of `total`.
        var done = 0
        var total = 0

        var fraction: Double? { total > 0 ? Double(done) / Double(total) : nil }
    }
    private var waiting: [Job] = []
    @ObservationIgnored private var runner: Task<Void, Never>?

    private init() {}

    /// Everything a scan needs, taken from the audiobook up front: the scan outlives the view
    /// or the load that asked for it.
    private struct Job {
        let audiobookID: UUID
        let title: String
        let url: URL
        let duration: TimeInterval
        let chapters: [CreditsCandidates.Chapter]
        let metadata: CreditsClassifier.Metadata
        let language: String?
        let near: TimeInterval
        let asked: Bool
    }

    func isBusy(with audiobookID: UUID) -> Bool {
        scanning == audiobookID || waiting.contains { $0.audiobookID == audiobookID }
    }

    // MARK: - Asking for a scan

    /// Scans `audiobook` unless that was done already, here or on another device.
    /// - Parameters:
    ///   - time: where playback is; the credits from there on are looked for first.
    ///   - asked: the listener asked for it, so it runs whatever the setting says and again
    ///     even if the audiobook was scanned before.
    func detect(_ audiobook: AudiobookModel, near time: TimeInterval = 0, asked: Bool = false) {
        let id = audiobook.id
        guard !isBusy(with: id), !Self.isUnderTest else { return }
        if !asked {
            guard Self.isEnabled, CreditsSkipMode.current != .off,
                  !CreditsStore.shared.isScanned(id, detectorVersion: Self.version) else { return }
        }
        guard let url = audiobook.resolvedFileURL, url.isFileURL,
              FileManager.default.fileExists(atPath: url.path) else { return }
        let job = Job(
            audiobookID: id,
            title: audiobook.title ?? "",
            url: url,
            duration: audiobook.duration,
            chapters: audiobook.sortedChapters.map {
                CreditsCandidates.Chapter(title: $0.title ?? "", range: $0.startTime..<max($0.endTime, $0.startTime))
            },
            metadata: CreditsClassifier.Metadata(
                title: audiobook.title,
                author: audiobook.author,
                narrator: audiobook.narrator
            ),
            language: TranscriptionRequest.storedLanguage(for: id),
            near: time,
            asked: asked
        )
        if asked {
            waiting.insert(job, at: 0)
        } else {
            waiting.append(job)
        }
        guard runner == nil else { return }
        runner = Task {
            while !waiting.isEmpty {
                let next = waiting.removeFirst()
                scanning = next.audiobookID
                progress = Progress(audiobookID: next.audiobookID, title: next.title)
                stopRequested = false
                await run(next)
                scanning = nil
                progress = nil
            }
            runner = nil
        }
    }

    /// The listener stops the scan of `audiobookID`. What it found so far stays; the audiobook
    /// is not recorded as scanned.
    func cancel(_ audiobookID: UUID) {
        waiting.removeAll { $0.audiobookID == audiobookID }
        if scanning == audiobookID {
            stopRequested = true
            question?.cancel()
        }
    }

    func dismissMissedAnswer() { missedAnswer = nil }

    /// Audiobooks that have just arrived in the Library are scanned without waiting for a play.
    func detectRecentImports(in audiobooks: [AudiobookModel]) {
        let cutoff = Date().addingTimeInterval(-Self.recentImport)
        for audiobook in audiobooks where audiobook.dateAdded > cutoff {
            detect(audiobook)
        }
    }

    // MARK: - Scanning

    private func run(_ job: Job) async {
        guard job.asked || Self.deviceIsWilling else { return }
        let tracks = await AudiobookPlayer.makeTracks(at: job.url, fallbackDuration: job.duration)
        guard let last = tracks.last else { return }
        // A file from the middle: the first is often nothing but the publisher's announcement.
        let resolved = await SpeechTranscriptionManager.resolvedLocale(
            for: tracks[tracks.count / 2].url, audiobookID: job.audiobookID, preferred: job.language, downloads: false
        )
        guard let locale = resolved else { return }

        let duration = last.end
        let titled = job.chapters.filter { CreditsCandidates.hintsAtCredits($0.title) }.map {
            CreditsClassifier.Titled(range: $0.range, kind: CreditsCandidates.kind(ofTitle: $0.title))
        }
        let windows = Self.ordered(
            CreditsCandidates.windows(chapters: job.chapters, duration: duration, cap: Self.cap),
            from: job.near
        )
        // One more step, for ChatGPT to answer.
        progress?.total = windows.count + (ChatGPTAccount.shared.answers(for: .credits) ? 1 : 0)
        var heard: [Heard] = []
        for window in windows {
            guard !stopRequested, job.asked || Self.deviceIsWilling, isInLibrary(job.audiobookID) else { return }
            let words: [CreditsClassifier.Word]
            do {
                words = try await Self.recognise(window, in: tracks, locale: locale)
            } catch {
                // Not recorded as scanned: the next play tries again.
                Log.transcription.debug("🎬 CreditsDetector: Scan stopped: \(error)")
                return
            }
            let spans = CreditsClassifier.spans(
                in: words,
                window: window,
                edges: job.chapters.map(\.range.lowerBound),
                titled: titled,
                metadata: job.metadata,
                duration: duration
            )
            // The audiobook may have left the Library while its audio was being heard.
            guard isInLibrary(job.audiobookID) else { return }
            CreditsStore.shared.replaceDetected(
                in: window,
                with: spans,
                for: job.audiobookID,
                detectorVersion: Self.version
            )
            if !spans.isEmpty {
                GlobalAudioManager.shared.creditsDetected(in: job.audiobookID)
            }
            heard.append(Heard(window: window, passages: ChatGPTCredits.passages(
                in: words, window: window, chapters: job.chapters, duration: duration
            )))
            progress?.done += 1
        }
        await askChatGPT(about: heard, of: job, duration: duration)
        guard !stopRequested, isInLibrary(job.audiobookID) else { return }
        CreditsStore.shared.recordScan(
            of: job.audiobookID,
            detectorVersion: Self.version,
            language: locale.identifier
        )
        Log.transcription.debug("🎬 CreditsDetector: Scanned \(windows.count) stretches")
    }

    /// What was heard in one stretch, for ChatGPT.
    private struct Heard {
        let window: Range<TimeInterval>
        let passages: [ChatGPTCredits.Passage]
    }

    /// The listener's ChatGPT has the last word, if they said yes to that. Without an answer, what this
    /// device found stays, and the listener is told.
    private func askChatGPT(about heard: [Heard], of job: Job, duration: TimeInterval) async {
        guard ChatGPTAccount.shared.answers(for: .credits), heard.contains(where: { !$0.passages.isEmpty }) else { return }
        let question = Task {
            try await ChatGPTCredits().spans(in: heard.flatMap(\.passages), metadata: job.metadata, duration: duration)
        }
        self.question = question
        defer { self.question = nil }
        do {
            let spans = try await question.value
            guard !stopRequested, isInLibrary(job.audiobookID) else { return }
            for window in heard.map(\.window) {
                CreditsStore.shared.replaceDetected(
                    in: window,
                    with: spans.filter { window.contains(($0.start + $0.end) / 2) },
                    for: job.audiobookID,
                    detectorVersion: Self.version
                )
            }
            missedAnswer = nil
            if !spans.isEmpty { GlobalAudioManager.shared.creditsDetected(in: job.audiobookID) }
        } catch ChatGPTFailure.withdrawn {
            // They went back to this device meanwhile.
        } catch let failure as ChatGPTFailure {
            missedAnswer = MissedAnswer(title: job.title, failure: failure)
        } catch {
            // Stopped by the listener.
        }
    }

    private func isInLibrary(_ audiobookID: UUID) -> Bool {
        AudiobookManager.shared.audiobooks.contains { $0.id == audiobookID }
    }

    /// The stretches from `time` on first, in order, then the ones already behind.
    nonisolated static func ordered(
        _ windows: [Range<TimeInterval>],
        from time: TimeInterval
    ) -> [Range<TimeInterval>] {
        windows.filter { $0.upperBound > time } + windows.filter { $0.upperBound <= time }
    }

    /// Unasked work waits for a device that is neither saving power nor hot.
    static var deviceIsWilling: Bool {
        let process = ProcessInfo.processInfo
        guard !process.isLowPowerModeEnabled else { return false }
        return process.thermalState == .nominal || process.thermalState == .fair
    }

    /// Unit tests load audiobooks all the time; none of them should start the recogniser.
    static var isUnderTest: Bool {
        NSClassFromString("XCTestCase") != nil
    }

    /// The words of one stretch on the audiobook's timeline, across every file it spans.
    static func recognise(
        _ window: Range<TimeInterval>,
        in tracks: [AudiobookTrack],
        locale: Locale
    ) async throws -> [CreditsClassifier.Word] {
        var words: [CreditsClassifier.Word] = []
        for track in tracks where track.end > window.lowerBound && track.start < window.upperBound {
            let start = max(window.lowerBound, track.start) - track.start
            let end = min(window.upperBound, track.end) - track.start
            guard end > start else { continue }
            let segments = try await SpeechTranscriptionManager.recogniseForDetection(
                url: track.url,
                start: start,
                end: end,
                locale: locale
            )
            words += segments.map {
                CreditsClassifier.Word(text: $0.text, start: $0.start + track.start, end: $0.end + track.start)
            }
        }
        return words
    }
}
