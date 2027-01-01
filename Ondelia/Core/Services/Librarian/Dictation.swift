import AVFoundation
import Foundation
import Observation
import Speech

/// Writes down what the listener says, on this device. The audiobook pauses meanwhile, and goes on after.
@MainActor
@Observable
final class Dictation {
    enum Problem: Error { case microphoneOff, unavailable }

    static var isSupported: Bool { SpeechTranscriber.isAvailable }

    /// Asked for, with the microphone not open yet: the listener's permission comes first, or a download.
    private(set) var isStarting = false
    private(set) var isListening = false
    var isOn: Bool { isStarting || isListening }
    /// What was heard since it started; the last words can still change.
    private(set) var text = ""
    var problem: Problem?

    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var microphone: Microphone?
    @ObservationIgnored private var silence: Task<Void, Never>?
    @ObservationIgnored private var isDiscarded = false

    func start(in locale: Locale) {
        guard listening == nil else { return }
        text = ""
        problem = nil
        isDiscarded = false
        isStarting = true
        listening = Task {
            do {
                try await listen(in: locale)
            } catch {
                // Cancelled, it fails too, and there is nothing to say about it.
                if !Task.isCancelled {
                    Log.audio.error("Dictation failed: \(error.localizedDescription)")
                    problem = error as? Problem ?? .unavailable
                }
            }
            silence?.cancel()
            (isStarting, isListening) = (false, false)
            listening = nil
        }
    }

    /// Stops the microphone; what was just said is still written down. `discarding` drops it, once the
    /// message has gone.
    func stop(discarding: Bool = false) {
        silence?.cancel()
        isDiscarded = discarding
        microphone?.stop()
        if discarding || microphone == nil { listening?.cancel() }
    }

    /// `draft` with what was heard so far, `new`, in place of what was heard before, `old`. What the listener typed
    /// meanwhile stays.
    static func draft(_ draft: String, with new: String, after old: String) -> String {
        if !old.isEmpty, let heard = draft.range(of: old, options: .backwards) {
            return draft.replacingCharacters(in: heard, with: new)
        }
        // They changed the words heard: only what follows can be added.
        let more = old.isEmpty ? new : new.hasPrefix(old) ? String(new.dropFirst(old.count)) : ""
        guard let last = draft.last, let first = more.first else { return draft + more }
        return draft + (last.isWhitespace || first.isWhitespace || first.isPunctuation ? "" : " ") + more
    }

    private func listen(in locale: Locale) async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw Problem.microphoneOff }
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else { throw Problem.unavailable }
        let transcriber = SpeechTranscriber(
            locale: supported, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: []
        )
        if let missing = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await missing.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw Problem.unavailable
        }
        try Task.checkCancellation()

        let audio = GlobalAudioManager.shared
        let wasPlaying = audio.playbackState == .playing
        if wasPlaying { audio.pausePlayback() }
        do {
            let microphone = try await Microphone.open(format: format)
            self.microphone = microphone
            (isStarting, isListening) = (false, true)
            defer {
                microphone.stop()
                self.microphone = nil
            }
            try await write(what: microphone.input, says: transcriber)
        } catch {
            await audio.takeBackAudioSession(resuming: wasPlaying)
            throw error
        }
        await audio.takeBackAudioSession(resuming: wasPlaying)
    }

    private func write(what input: AsyncStream<AnalyzerInput>, says transcriber: SpeechTranscriber) async throws {
        let reader = Task {
            var settled = ""
            for try await result in transcriber.results {
                guard !isDiscarded else { return }
                let heard = String(result.text.characters)
                if result.isFinal { settled += heard }
                text = result.isFinal ? settled : settled + heard
                stop(after: 2.5)
            }
        }
        defer { reader.cancel() }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.start(inputSequence: input)
        // Time to think, at first; then, without a new word, the sentence is over.
        stop(after: 10)
        // Returns once the microphone has stopped and the last words are written.
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await reader.value
    }

    private func stop(after seconds: Double) {
        silence?.cancel()
        silence = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { microphone?.stop() }
        }
    }
}

/// The microphone, in the format the recogniser takes. Unchecked: `engine` is only touched by `open` and
/// `stop`, one after the other.
private final class Microphone: @unchecked Sendable {
    let input: AsyncStream<AnalyzerInput>
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let engine = AVAudioEngine()

    private init() { (input, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self) }

    /// Off the main actor: the session's calls wait for the audio server, and the engine calls its tap on
    /// a thread of its own.
    @concurrent
    static func open(format: AVAudioFormat) async throws -> Microphone {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default)
        try session.setActive(true)

        let microphone = Microphone()
        let node = microphone.engine.inputNode
        let source = node.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0, let converter = AVAudioConverter(from: source, to: format) else {
            throw Dictation.Problem.unavailable
        }
        node.installTap(onBus: 0, bufferSize: 4096, format: source) { [continuation = microphone.continuation] buffer, _ in
            if let converted = try? converter.converted(buffer) { continuation.yield(AnalyzerInput(buffer: converted)) }
        }
        microphone.engine.prepare()
        try microphone.engine.start()
        return microphone
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation.finish()
    }
}
