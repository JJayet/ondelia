import Foundation
import Speech
import AVFoundation

extension SpeechTranscriptionManager {
    /// Recognises one stretch of a file for credits detection, or for a chapter's note, and returns
    /// its words, in the file's own seconds.
    ///
    /// Apart from `transcribe` on purpose: nothing here touches the transcript view's state or
    /// its cache. What runs unasked only uses the languages the device already has: `downloads` is
    /// for what the listener asked for.
    static func recogniseForDetection(
        url: URL,
        start: TimeInterval,
        end: TimeInterval,
        locale: Locale,
        downloads: Bool = false
    ) async throws -> [TranscriptionSegment] {
        try await recognise(url: url, start: start, end: end, with: makeTranscriber(locale: locale), downloads: downloads)
            .flatMap { makeSegments(timings(in: $0)) }
    }

    /// Recognises a few seconds in `locale`, for `SpokenLanguage` to compare languages by.
    static func sample(
        url: URL,
        start: TimeInterval,
        end: TimeInterval,
        locale: Locale,
        downloads: Bool
    ) async throws -> SpokenLanguage.Sample {
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [],
            attributeOptions: [.transcriptionConfidence]
        )
        let texts = try await recognise(url: url, start: start, end: end, with: transcriber, downloads: downloads)
        let text = texts.map { String($0.characters) }.joined(separator: " ")
        let confidences = texts.flatMap { $0.runs.compactMap(\.transcriptionConfidence) }
        return SpokenLanguage.Sample(
            locale: locale,
            words: text.split(whereSeparator: \.isWhitespace).count,
            confidence: confidences.isEmpty ? 0 : confidences.reduce(0, +) / Double(confidences.count),
            likelihood: SpokenLanguage.likelihood(of: locale, in: text)
        )
    }

    private static func recognise(
        url: URL,
        start: TimeInterval,
        end: TimeInterval,
        with transcriber: SpeechTranscriber,
        downloads: Bool
    ) async throws -> [AttributedString] {
        guard url.isFileURL else { throw TranscriptionError.streamed }
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        if let missing = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            guard downloads else { throw TranscriptionError.assetInstallationFailed }
            shared.isDownloadingModel = true
            defer { shared.isDownloadingModel = false }
            try await missing.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw TranscriptionError.recognizerUnavailable
        }

        // Results must be consumed while analysis runs, so start collecting first.
        let collector = Task {
            var texts: [AttributedString] = []
            for try await result in transcriber.results { texts.append(result.text) }
            return texts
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
        let texts = try await collector.value
        try Task.checkCancellation()
        return texts
    }
}
