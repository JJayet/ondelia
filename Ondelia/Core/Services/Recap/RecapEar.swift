import Foundation
import LibraryModels
import Playback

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
    private let tracks: [AudiobookTrack]
    private let locale: Locale
    private let downloads: Bool

    /// - Parameter downloads: whether the language may be fetched. Only when the listener asked for notes.
    init(_ audio: RecapAudio, downloads: Bool) async throws {
        tracks = await AudiobookPlayer.makeTracks(at: audio.url, fallbackDuration: audio.duration)
        guard !tracks.isEmpty, let locale = await SpeechTranscriptionManager.resolvedLocale(
            // A file from the middle: the first is often nothing but the publisher's announcement.
            for: tracks[tracks.count / 2].url, audiobookID: audio.audiobookID, preferred: audio.language, downloads: downloads
        ) else { throw RecapFailure.unheard }
        self.locale = locale
        self.downloads = downloads
    }

    /// The words of `range` on the audiobook's timeline, across every file it spans.
    func hear(_ range: Range<TimeInterval>) async throws -> String {
        var text = ""
        for track in tracks where track.end > range.lowerBound && track.start < range.upperBound {
            let start = max(range.lowerBound, track.start) - track.start
            let end = min(range.upperBound, track.end) - track.start
            guard end > start else { continue }
            let segments = try await SpeechTranscriptionManager.recogniseForDetection(
                url: track.url, start: start, end: end, locale: locale, downloads: downloads
            )
            text += segments.map(\.text).joined() + " "
        }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
