import Foundation
import Speech
import AVFoundation

extension SpeechTranscriptionManager {
    /// Recognises one stretch of a file for credits detection and returns its words, in the
    /// file's own seconds.
    ///
    /// Apart from `transcribe` on purpose: nothing here touches the transcript view's state or
    /// its cache, and the language asset is never downloaded for it. Detection runs unasked, so
    /// it only uses what the device already has.
    static func recogniseForDetection(
        url: URL,
        start: TimeInterval,
        end: TimeInterval,
        locale: Locale
    ) async throws -> [TranscriptionSegment] {
        guard url.isFileURL else { throw TranscriptionError.streamed }
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        let transcriber = makeTranscriber(locale: locale)
        guard try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) == nil else {
            throw TranscriptionError.assetInstallationFailed
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw TranscriptionError.recognizerUnavailable
        }

        // Results must be consumed while analysis runs, so start collecting first.
        let collector = Task {
            var segments: [TranscriptionSegment] = []
            for try await result in transcriber.results {
                segments += makeSegments(timings(in: result.text))
            }
            return segments
        }
        defer { collector.cancel() }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let input = AudioWindowSequence(url: url, start: start, end: end, format: format)
        try await withTaskCancellationHandler {
            try await analyzer.start(inputSequence: input)
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } onCancel: {
            Task { await analyzer.cancelAndFinishNow() }
        }
        let segments = try await collector.value
        try Task.checkCancellation()
        return segments
    }
}
