import Foundation
import LibraryModels
import Playback
import UIKit

/// The files a chapter is heard in.
struct RecapAudio: Sendable {
    let audiobookID: UUID
    let url: URL
    let duration: TimeInterval
    /// The listener's own choice for the transcript, when they made one.
    let language: String?

    /// Nil for an audiobook whose audio is not on this device.
    @MainActor
    static func of(_ audiobook: AudiobookModel) -> RecapAudio? {
        guard let url = audiobook.resolvedFileURL, url.isFileURL, FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        return RecapAudio(
            audiobookID: audiobook.id, url: url, duration: audiobook.duration,
            language: TranscriptionRequest.storedLanguage(for: audiobook.id)
        )
    }
}

/// Writes down stretches of one audiobook for a note, on this device whoever writes the note.
@MainActor
struct RecapEar {
    /// How many blocks are heard at a time. Three take half as long as one after another.
    private static let atOnce = 3

    private let tracks: [AudiobookTrack]
    private let locale: Locale
    private let downloads: Bool
    private let words: HeardWords
    /// Whatever the number of chapters heard together.
    private let turnstile = Turnstile(atOnce)

    /// - Parameter downloads: whether the language may be fetched. Only when the listener asked for notes.
    init(_ audio: RecapAudio, downloads: Bool) async throws {
        tracks = await AudiobookPlayer.makeTracks(at: audio.url, fallbackDuration: audio.duration)
        guard !tracks.isEmpty, let locale = await SpeechTranscriptionManager.resolvedLocale(
            // A file from the middle: the first is often nothing but the publisher's announcement.
            for: tracks[tracks.count / 2].url, audiobookID: audio.audiobookID, preferred: audio.language, downloads: downloads
        ) else { throw RecapFailure.unheard }
        self.locale = locale
        self.downloads = downloads
        words = HeardWords(of: audio.audiobookID)
    }

    /// The words of `range` on the audiobook's timeline.
    func hear(_ range: Range<TimeInterval>) async throws -> String {
        // Out of sight, nobody waits for what they did not ask for, and the system stops an app that works too hard.
        let width = UIApplication.shared.applicationState == .background && !downloads ? 1 : Self.atOnce
        return try await words.hear(range, in: locale.identifier, atOnce: width, with: recognise)
    }

    /// Across every file it spans.
    private func recognise(_ range: Range<TimeInterval>) async throws -> [TranscriptionSegment] {
        try await turnstile.enter()
        defer { turnstile.leave() }
        do {
            return try await recogniseAlone(range)
        } catch {
            // Perhaps too many at once for this device.
            if !(error is CancellationError) { turnstile.narrow() }
            throw error
        }
    }

    private func recogniseAlone(_ range: Range<TimeInterval>) async throws -> [TranscriptionSegment] {
        var words: [TranscriptionSegment] = []
        for track in tracks where track.end > range.lowerBound && track.start < range.upperBound {
            let start = max(range.lowerBound, track.start) - track.start
            let end = min(range.upperBound, track.end) - track.start
            guard end > start else { continue }
            let segments = try await SpeechTranscriptionManager.recogniseForDetection(
                url: track.url, start: start, end: end, locale: locale, downloads: downloads
            )
            words += segments.moved(by: track.start)
        }
        return words
    }
}

/// Lets a few through at a time, in the order they came.
@MainActor
final class Turnstile {
    private var limit: Int
    private var inside = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ limit: Int) { self.limit = limit }

    func enter() async throws {
        // Whoever leaves gives their place.
        if inside < limit { inside += 1 } else { await withCheckedContinuation { waiting.append($0) } }
        if Task.isCancelled {
            leave()
            throw CancellationError()
        }
    }

    func leave() {
        if inside <= limit, !waiting.isEmpty { waiting.removeFirst().resume() } else { inside -= 1 }
    }

    /// One at a time from now on.
    func narrow() { limit = 1 }
}
