import Foundation
import NaturalLanguage
import Playback
import Speech

/// Finds out which language an audiobook is read in, by listening to a little of it.
///
/// `SpeechTranscriber` has to be told the language and there is no system call that hears it,
/// so the same few seconds are recognised in each language the audiobook is likely to be in.
/// The right one is sure of its words, and its text reads like that language; the others guess.
///
/// Neither the file's own tag nor the device language is taken at its word: plenty of files are
/// tagged English whatever they are, and people listen in more than one language.
enum SpokenLanguage {
    /// What recognising the sample in one language gave.
    struct Sample: Equatable, Sendable {
        let locale: Locale
        let words: Int
        /// Mean confidence of the words, 0 to 1.
        let confidence: Double
        /// How much the text reads like the locale's language, 0 to 1.
        let likelihood: Double

        /// Confidence counts for most: a recogniser writes real words of its own language
        /// whatever it hears, which on its own reads well.
        var score: Double { confidence * (0.5 + likelihood / 2) }
    }

    static let sampleLength: TimeInterval = 20
    /// Fewer words than this is music or silence, not narration.
    static let fewestWords = 12
    /// Good enough to stop looking.
    static let sureScore = 0.75
    /// Below this the audiobook is in none of the languages tried.
    static let plausibleScore = 0.45
    /// The most languages tried: each takes a fraction of a second.
    static let mostCandidates = 6

    /// The language the samples point to; nil when none of them is plausible.
    static func best(of samples: [Sample]) -> Sample? {
        samples.filter { $0.words >= fewestWords && $0.score >= plausibleScore }.max { $0.score < $1.score }
    }

    /// Whether the samples held narration at all, so that no plausible language means another
    /// language and not a stretch of music.
    static func heardNarration(in samples: [Sample]) -> Bool {
        samples.contains { $0.words >= fewestWords }
    }

    /// Where to listen: well past the publisher's announcement, which can be in another language.
    static func samplePositions(in duration: TimeInterval) -> [TimeInterval] {
        guard duration > sampleLength * 3 else { return [0] }
        return [0.4, 0.7].map { duration * $0 }
    }

    /// One locale per language, in order.
    static func distinct(_ locales: [Locale]) -> [Locale] {
        var seen: Set<String> = []
        return locales.filter { locale in
            guard let code = locale.language.languageCode?.identifier else { return false }
            return seen.insert(code).inserted
        }
    }

    // MARK: - Listening

    enum Finding: Equatable {
        case language(Locale)
        /// Narration, in none of the languages this device could try.
        case another
        /// Nothing to go by: music, silence, or no recogniser.
        case unclear
    }

    /// Listens to the audio file at `url`.
    /// - Parameters:
    ///   - declared: the language the file is tagged with.
    ///   - titles: the audiobook's and its chapters' titles, a hint for what to try.
    ///   - downloads: whether a language the device does not have yet may be fetched. Only when
    ///     the listener asked for a transcript, which needs it anyway.
    static func detect(in url: URL, declared: Locale?, titles: [String], downloads: Bool) async -> Finding {
        let likely = [declared, language(ofTitles: titles)].compactMap { $0 }
            + Locale.preferredLanguages.map(Locale.init(identifier:))
        var likelySupported: [Locale] = []
        for locale in likely {
            if let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) { likelySupported.append(supported) }
        }
        let installed = await SpeechTranscriber.installedLocales
        let installedCodes = Set(installed.compactMap { $0.language.languageCode?.identifier })
        let isInstalled = { (locale: Locale) in
            locale.language.languageCode.map { installedCodes.contains($0.identifier) } ?? false
        }
        likelySupported = distinct(likelySupported)
        // What the device has first: a sure answer there spares the download.
        let here = distinct(likelySupported.filter(isInstalled) + installed).prefix(mostCandidates)
        let away = downloads ? likelySupported.filter { !isInstalled($0) }.prefix(mostCandidates - here.count) : []
        let candidates = Array(here) + Array(away)
        guard !candidates.isEmpty else { return .unclear }

        let duration = await AudiobookPlayer.assetDuration(of: url) ?? 0
        for position in samplePositions(in: duration) {
            var samples: [Sample] = []
            for locale in candidates {
                guard !Task.isCancelled else { return .unclear }
                do {
                    let sample = try await SpeechTranscriptionManager.sample(
                        url: url, start: position, end: position + sampleLength, locale: locale, downloads: downloads
                    )
                    samples.append(sample)
                    let score = sample.score.formatted(.number.precision(.fractionLength(2)))
                    Log.transcription.debug("🌍 SpokenLanguage: \(locale.identifier, privacy: .public) \(score, privacy: .public)")
                    if sample.words >= fewestWords, sample.score >= sureScore { return .language(locale) }
                } catch {
                    Log.transcription.debug("🌍 SpokenLanguage: \(locale.identifier, privacy: .public) not tried: \(error)")
                }
            }
            if let best = best(of: samples) { return .language(best.locale) }
            // Music there: try further on.
            if heardNarration(in: samples) { return .another }
        }
        return .unclear
    }

    /// The language the titles are written in, when they say enough to tell.
    static func language(ofTitles titles: [String]) -> Locale? {
        // "Chapter 12" says what the tool that made the file speaks.
        let text = titles.filter { $0.rangeOfCharacter(from: .decimalDigits) == nil }.joined(separator: ". ")
        guard text.count >= 20 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let (language, probability) = recognizer.languageHypotheses(withMaximum: 1).first, probability >= 0.6 else {
            return nil
        }
        return Locale(identifier: language.rawValue)
    }

    /// How much `text` reads like `locale`'s language, 0 to 1.
    static func likelihood(of locale: Locale, in text: String) -> Double {
        guard let code = locale.language.languageCode?.identifier(.alpha2) ?? locale.language.languageCode?.identifier else {
            return 0
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        // "zh-Hans" and "zh-Hant" are both Chinese here.
        return recognizer.languageHypotheses(withMaximum: 5)
            .filter { $0.key.rawValue == code || $0.key.rawValue.hasPrefix(code + "-") }
            .values.reduce(0, +)
    }
}
