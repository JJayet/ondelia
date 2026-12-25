import AVFoundation

/// What says a recap out loud, one sentence at a time.
@MainActor
protocol RecapVoice: AnyObject {
    /// `onEnd` once the sentence was said to its end; never for one that was stopped.
    func say(_ sentence: String, in language: String, onEnd: @escaping @MainActor () -> Void)
    func pause()
    func resume()
    func stop()
}

/// The system's voice, the best one the listener has for the language.
@MainActor
final class SystemRecapVoice: NSObject, RecapVoice {
    private let synthesizer = AVSpeechSynthesizer()
    private var spoken: (sentence: AVSpeechUtterance, onEnd: @MainActor () -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func say(_ sentence: String, in language: String, onEnd: @escaping @MainActor () -> Void) {
        stop()
        let utterance = AVSpeechUtterance(string: sentence)
        utterance.voice = voice(for: language)
        utterance.postUtteranceDelay = 0.2
        spoken = (utterance, onEnd)
        synthesizer.speak(utterance)
    }

    func pause() { synthesizer.pauseSpeaking(at: .word) }
    func resume() { synthesizer.continueSpeaking() }

    func stop() {
        spoken = nil
        if synthesizer.isSpeaking || synthesizer.isPaused { synthesizer.stopSpeaking(at: .immediate) }
    }

    /// Listing the voices takes a moment, and there is one to find for each sentence.
    private var voices: [String: AVSpeechSynthesisVoice] = [:]

    private func voice(for language: String) -> AVSpeechSynthesisVoice? {
        if let known = voices[language] { return known }
        let found = Self.bestVoice(for: language)
        voices[language] = found
        return found
    }

    /// The best quality there is, then the listener's own region: "fr" may be any French.
    static func bestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let code = Locale(identifier: language).language.languageCode?.identifier ?? language
        let region = Locale.current.region?.identifier
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            Locale(identifier: $0.language).language.languageCode?.identifier == code && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        return voices.max { rank($0, region) < rank($1, region) } ?? AVSpeechSynthesisVoice(language: language)
    }

    private static func rank(_ voice: AVSpeechSynthesisVoice, _ region: String?) -> (Int, Int, Int) {
        (
            voice.quality.rawValue,
            region.map { voice.language.hasSuffix($0) } == true ? 1 : 0,
            // Among equals, the one the system would have taken.
            voice.identifier == AVSpeechSynthesisVoice(language: voice.language)?.identifier ? 1 : 0
        )
    }
}

extension SystemRecapVoice: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finished = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard let spoken, ObjectIdentifier(spoken.sentence) == finished else { return }
            self.spoken = nil
            spoken.onEnd()
        }
    }
}
