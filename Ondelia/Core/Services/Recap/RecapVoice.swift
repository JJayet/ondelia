import AVFoundation
import Synchronization

/// What says a recap out loud, one sentence at a time.
@MainActor
protocol RecapVoice: AnyObject {
    /// `onWord` as each word begins, with how many characters of the sentence are behind it. `onEnd` once the sentence
    /// was said to its end. Neither for one that was stopped.
    func say(
        _ sentence: String, in language: String, onWord: @escaping @MainActor (Int) -> Void,
        onEnd: @escaping @MainActor () -> Void
    )
    func pause()
    func resume()
    func stop()
}

/// The system's voice, the best one the listener has for the language.
@MainActor
final class SystemRecapVoice: RecapVoice {
    private let speech = Speech()
    private var count = 0
    /// The sentence being said, by its number.
    private var saying: Int?

    func say(
        _ sentence: String, in language: String, onWord: @escaping @MainActor (Int) -> Void,
        onEnd: @escaping @MainActor () -> Void
    ) {
        count += 1
        let number = count
        saying = number
        speech.say(sentence, in: language) { [weak self] place in
            if self?.saying == number { onWord(place) }
        } onEnd: { [weak self] in
            // Stopped, or followed by another, while its end was on its way here.
            guard let self, saying == number else { return }
            saying = nil
            onEnd()
        }
    }

    func pause() { speech.pause() }
    func resume() { speech.resume() }

    func stop() {
        saying = nil
        speech.stop()
    }
}

/// The system's synthesizer, on a queue of its own. Listing the voices and saying the first word can take
/// it seconds, during which the screen would not answer.
private final class Speech: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "io.jayet.Isora.recap-voice", qos: .userInitiated)

    // Only touched on the queue.
    private var synthesizer: AVSpeechSynthesizer?
    private var current: (utterance: AVSpeechUtterance, onWord: @MainActor (Int) -> Void, onEnd: @MainActor () -> Void)?

    func say(
        _ sentence: String, in language: String, onWord: @escaping @MainActor (Int) -> Void,
        onEnd: @escaping @MainActor () -> Void
    ) {
        queue.async { [self] in
            silence()
            let synthesizer = self.synthesizer ?? AVSpeechSynthesizer()
            synthesizer.delegate = self
            self.synthesizer = synthesizer
            let utterance = AVSpeechUtterance(string: sentence)
            utterance.voice = RecapVoices.best(for: language)
            utterance.postUtteranceDelay = 0.2
            current = (utterance, onWord, onEnd)
            synthesizer.speak(utterance)
        }
    }

    func pause() { queue.async { [self] in _ = synthesizer?.pauseSpeaking(at: .word) } }
    func resume() { queue.async { [self] in _ = synthesizer?.continueSpeaking() } }
    func stop() { queue.async { [self] in silence() } }

    private func silence() {
        current = nil
        guard let synthesizer, synthesizer.isSpeaking || synthesizer.isPaused else { return }
        synthesizer.stopSpeaking(at: .immediate)
    }

    func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance
    ) {
        let (spoken, place) = (ObjectIdentifier(utterance), range.location)
        queue.async { [self] in
            guard let current, ObjectIdentifier(current.utterance) == spoken else { return }
            let onWord = current.onWord
            Task { @MainActor in onWord(place) }
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finished = ObjectIdentifier(utterance)
        queue.async { [self] in
            guard let ended = current, ObjectIdentifier(ended.utterance) == finished else { return }
            current = nil
            let onEnd = ended.onEnd
            Task { @MainActor in onEnd() }
        }
    }
}

/// Which of the system's voices says the recaps.
enum RecapVoices {
    /// There is one to find for each sentence, and listing them is slow.
    private static let known = Mutex<[String: AVSpeechSynthesisVoice]>([:])

    static func best(for language: String) -> AVSpeechSynthesisVoice? {
        known.withLock { $0[language] } ?? find(for: language)
    }

    /// Looks again: the listener may have downloaded a better one.
    @concurrent
    static func bestNow(for language: String) async -> AVSpeechSynthesisVoice? { find(for: language) }

    /// The best quality there is, then the listener's own region: "fr" may be any French.
    private static func find(for language: String) -> AVSpeechSynthesisVoice? {
        let code = Locale(identifier: language).language.languageCode?.identifier ?? language
        let region = Locale.current.region?.identifier
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            Locale(identifier: $0.language).language.languageCode?.identifier == code && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        // Among equals, the one the system would have taken. Asked once for each region: it answers slowly.
        let usual = Set(Set(candidates.map(\.language)).compactMap { AVSpeechSynthesisVoice(language: $0)?.identifier })
        func rank(_ voice: AVSpeechSynthesisVoice) -> (Int, Int, Int) {
            (
                voice.quality.rawValue,
                region.map { voice.language.hasSuffix($0) } == true ? 1 : 0,
                usual.contains(voice.identifier) ? 1 : 0
            )
        }
        let found = candidates.max { rank($0) < rank($1) } ?? AVSpeechSynthesisVoice(language: language)
        known.withLock { $0[language] = found }
        return found
    }
}
