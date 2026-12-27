import Foundation

struct TranscriptionResult: Sendable {
    let text: String
    let segments: [TranscriptionSegment]
    let language: String
}

struct TranscriptionSegment: Codable, Equatable, Sendable {
    let text: String
    let start: Double
    let end: Double
}

extension [TranscriptionSegment] {
    var text: String { map(\.text).joined().trimmingCharacters(in: .whitespaces) }

    /// The same, `offset` later. The recogniser puts the space before each word but the first: that one gets its own,
    /// for what will come before it.
    func moved(by offset: TimeInterval) -> [TranscriptionSegment] {
        enumerated().map { index, word in
            TranscriptionSegment(
                text: index == 0 && !word.text.hasPrefix(" ") ? " \(word.text)" : word.text,
                start: word.start + offset, end: word.end + offset
            )
        }
    }
}

// MARK: - Error Types
enum TranscriptionError: Error, LocalizedError {
    case chapterNotFound
    case recognizerUnavailable
    case audioUnreadable
    case transcriptionFailed(Error)
    case assetInstallationFailed
    /// The book plays from the server, and only a file on this device can be transcribed.
    case streamed

    var errorDescription: String? {
        switch self {
        case .recognizerUnavailable:
            return NSLocalizedString("Speech recognizer unavailable", comment: "Transcription error")
        case .chapterNotFound, .audioUnreadable:
            return NSLocalizedString("Chapter file not found", comment: "Transcription error")
        case .transcriptionFailed(let error):
            return String(
                format: NSLocalizedString("Transcription failed: %@", comment: "Transcription error"),
                error.localizedDescription
            )
        case .streamed:
            return NSLocalizedString(
                "Download this book to transcribe it.",
                comment: "Transcription: the book is streamed"
            )
        case .assetInstallationFailed:
            return NSLocalizedString(
                "The language model could not be downloaded",
                comment: "Transcription error"
            )
        }
    }
}
