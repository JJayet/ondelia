import Foundation
import Playback

extension CreditsDetector {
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
