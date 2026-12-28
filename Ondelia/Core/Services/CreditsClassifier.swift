import Foundation
import LibraryModels

/// Finds opening and closing credits in the recognised words of one stretch of an audiobook.
///
/// Pure: words and timings in, spans out. The evidence is what credits say ("read by",
/// "all rights reserved") and the audiobook naming itself, its author or its narrator. Credits
/// are only ever found against an edge, the start or end of a chapter or of the audiobook: a
/// novel whose hero says "written by" in the middle of a chapter is still the novel.
enum CreditsClassifier {
    /// One recognised word, on the audiobook's timeline.
    struct Word: Equatable, Sendable {
        let text: String
        let start: TimeInterval
        let end: TimeInterval
    }

    /// What the audiobook says about itself, to recognise when it is read aloud.
    struct Metadata: Equatable, Sendable {
        var title: String?
        var author: String?
        var narrator: String?
    }

    /// A chapter whose title says it is credits. Not proof alone, `isProof` aside, but once the words
    /// agree, the whole chapter is: a cast list read out between two credit lines sounds like
    /// narration, and the title is what tells them apart.
    struct Titled: Equatable, Sendable {
        let range: Range<TimeInterval>
        /// What the title says they are, when it does.
        let kind: CreditsSpan.Kind?
        /// The title is enough, whatever the words: "Dedication", before the story.
        var isProof = false
    }

    /// Ordinary narration this long between two credit lines ends the credits.
    static let narrationLimit: TimeInterval = 20
    /// Credits are never this long; something else matched.
    static let longestSpan: TimeInterval = 5 * 60
    /// A chapter whose speech is at least this much credits is credits from end to end.
    static let wholeChapterShare = 0.7
    /// Spans at or above this are sure enough to skip; below, they are only suggestions.
    static let confident = CreditsSpan.sureConfidence
    /// Silence this long ends a sentence, whatever the punctuation says.
    static let sentenceGap: TimeInterval = 1.5

    // MARK: - Finding spans

    /// The credits within `window`.
    /// - Parameters:
    ///   - words: recognised words inside the window, in order.
    ///   - window: the stretch that was recognised. Nothing is known outside it.
    ///   - edges: every chapter start, plus the start and end of the audiobook.
    ///   - titled: the chapters whose title hints at credits.
    ///   - duration: the audiobook's length, to tell opening from closing when words do not.
    static func spans(
        in words: [Word],
        window: Range<TimeInterval>,
        edges: [TimeInterval],
        titled: [Titled] = [],
        metadata: Metadata,
        duration: TimeInterval
    ) -> [CreditsSpan] {
        stretches(in: words, window: window, edges: edges, duration: duration).flatMap { stretch in
            spans(
                in: stretch,
                lines: stretch.sentences.map {
                    Line(sentence: $0, evidence: evidence(in: $0.text, metadata: metadata))
                },
                titled: titled.first {
                    abs($0.range.lowerBound - stretch.range.lowerBound) <= CreditsSpan.boundsSlack
                        && abs($0.range.upperBound - stretch.range.upperBound) <= CreditsSpan.boundsSlack
                },
                duration: duration
            )
        }
    }

    private struct Line {
        let sentence: Sentence
        let evidence: Evidence
    }

    /// The part of a window between two neighbouring edges: a chapter, or as much of it as was
    /// recognised.
    struct Stretch: Equatable, Sendable {
        let range: Range<TimeInterval>
        let startKnown: Bool
        let endKnown: Bool
        let sentences: [Sentence]
    }

    static func stretches(
        in words: [Word],
        window: Range<TimeInterval>,
        edges: [TimeInterval],
        duration: TimeInterval
    ) -> [Stretch] {
        let sentences = sentences(from: words)
        let sorted = Set(edges + [0, duration]).sorted()
        return zip(sorted, sorted.dropFirst()).compactMap { lower, upper in
            guard upper > window.lowerBound, lower < window.upperBound else { return nil }
            return Stretch(
                range: lower..<upper,
                startKnown: lower >= window.lowerBound - CreditsSpan.boundsSlack,
                endKnown: upper <= window.upperBound + CreditsSpan.boundsSlack,
                sentences: sentences.filter { $0.start >= lower && $0.start < upper }
            )
        }
    }

    private static func spans(
        in stretch: Stretch,
        lines: [Line],
        titled: Titled?,
        duration: TimeInterval
    ) -> [CreditsSpan] {
        if let titled, titled.isProof, stretch.startKnown, stretch.endKnown {
            return [span(stretch.range, kind: titled.kind ?? .opening, score: 4)].compactMap { $0 }
        }
        let groups = clusters(in: lines)
        guard let first = groups.first, let last = groups.last else { return [] }
        let spoken = lines.reduce(0) { $0 + $1.sentence.length }
        let before = lines[..<first.lowerBound].reduce(0) { $0 + $1.sentence.length }
        let after = lines[(last.upperBound + 1)...].reduce(0) { $0 + $1.sentence.length }
        let touchesStart = stretch.startKnown && before <= narrationLimit
        let touchesEnd = stretch.endKnown && after <= narrationLimit

        // Nearly all the chapter says is credits, or one run of them reaches both of its edges:
        // the chapter is credits and nothing else.
        if stretch.startKnown, stretch.endKnown {
            let credits = groups.flatMap { lines[$0] }
            let creditsLength = credits.reduce(0) { $0 + $1.sentence.length }
            let share = spoken > 0 ? creditsLength / spoken : 0
            let total = credits.reduce(0) { $0 + $1.evidence.weight }
            let which = titled?.kind ?? kind(
                of: credits.map(\.evidence),
                midpoint: (stretch.range.lowerBound + stretch.range.upperBound) / 2,
                duration: duration
            )
            // The title and the words agree: sure enough to skip, however little was matched.
            if titled != nil, total >= 2 {
                return [span(stretch.range, kind: which, score: max(total, 4))].compactMap { $0 }
            }
            if share >= wholeChapterShare || (groups.count == 1 && touchesStart && touchesEnd) {
                return [span(stretch.range, kind: which, score: total)].compactMap { $0 }
            }
        }

        var found: [CreditsSpan?] = []
        if touchesStart {
            // Up to the next sentence when there is one, so the music after the last credit
            // line goes with the credits.
            var end = lines[first.upperBound].sentence.end
            if first.upperBound + 1 < lines.count {
                end = max(end, lines[first.upperBound + 1].sentence.start - 0.2)
            }
            end = min(end, stretch.range.upperBound)
            found.append(span(stretch.range.lowerBound..<end, kind: .opening, score: score(of: lines[first])))
        }
        if touchesEnd {
            let start = lines[last.lowerBound].sentence.start
            found.append(span(start..<stretch.range.upperBound, kind: .closing, score: score(of: lines[last])))
        }
        return found.compactMap { $0 }
    }

    /// The span over sentences somebody else took for credits, held to the same rules: against an edge, and
    /// not too long. Nil otherwise.
    static func span(over lines: ClosedRange<Int>, of stretch: Stretch, kind: CreditsSpan.Kind) -> CreditsSpan? {
        let sentences = stretch.sentences
        guard sentences.indices.contains(lines.lowerBound), sentences.indices.contains(lines.upperBound) else { return nil }
        let before = sentences[..<lines.lowerBound].reduce(0) { $0 + $1.length }
        let after = sentences[(lines.upperBound + 1)...].reduce(0) { $0 + $1.length }
        guard (stretch.startKnown && before <= narrationLimit) || (stretch.endKnown && after <= narrationLimit) else {
            return nil
        }
        // The music on either side goes with them, up to the edge or to the next sentence.
        let start = lines.lowerBound == 0 && stretch.startKnown
            ? stretch.range.lowerBound
            : sentences[lines.lowerBound].start
        var end = sentences[lines.upperBound].end
        if lines.upperBound + 1 < sentences.count {
            end = max(end, sentences[lines.upperBound + 1].start - 0.2)
        } else if stretch.endKnown {
            end = stretch.range.upperBound
        }
        return span(start..<max(start, min(end, stretch.range.upperBound)), kind: kind, score: 4)
    }

    /// Runs of lines that start and end on a credit line, with never more than
    /// `narrationLimit` of ordinary speech inside.
    private static func clusters(in lines: [Line]) -> [ClosedRange<Int>] {
        var result: [ClosedRange<Int>] = []
        var narration: TimeInterval = 0
        for (index, line) in lines.enumerated() {
            guard line.evidence.weight > 0 else {
                narration += line.sentence.length
                continue
            }
            if let last = result.last, narration <= narrationLimit {
                result[result.count - 1] = last.lowerBound...index
            } else {
                result.append(index...index)
            }
            narration = 0
        }
        return result
    }

    private static func score(of lines: ArraySlice<Line>) -> Int {
        lines.reduce(0) { $0 + $1.evidence.weight }
    }

    private static func span(_ range: Range<TimeInterval>, kind: CreditsSpan.Kind, score: Int) -> CreditsSpan? {
        guard score >= 2, range.upperBound > range.lowerBound,
              range.upperBound - range.lowerBound <= longestSpan else { return nil }
        return CreditsSpan(
            id: UUID(),
            start: range.lowerBound,
            end: range.upperBound,
            kind: kind,
            source: .detected,
            confidence: score >= 4 ? 0.9 : 0.5
        )
    }

    /// A chapter of nothing but credits says which it is ("you have been listening to"); when
    /// it does not, the half of the audiobook it sits in decides.
    private static func kind(
        of evidence: [Evidence],
        midpoint: TimeInterval,
        duration: TimeInterval
    ) -> CreditsSpan.Kind {
        let opening = evidence.reduce(0) { $0 + $1.opening }
        let closing = evidence.reduce(0) { $0 + $1.closing }
        if opening != closing { return opening > closing ? .opening : .closing }
        return midpoint < duration / 2 ? .opening : .closing
    }

    // MARK: - Sentences

    struct Sentence: Equatable, Sendable {
        var text: String
        var start: TimeInterval
        var end: TimeInterval

        var length: TimeInterval { max(end - start, 0) }
    }

    /// Words grouped into sentences, on punctuation and on silences.
    static func sentences(from words: [Word]) -> [Sentence] {
        var result: [Sentence] = []
        var current: Sentence?
        for word in words {
            let text = word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if var open = current, word.start - open.end <= sentenceGap {
                open.text += " " + text
                open.end = max(open.end, word.end)
                current = open
            } else {
                if let current { result.append(current) }
                current = Sentence(text: text, start: word.start, end: word.end)
            }
            if let last = text.last, ".!?…".contains(last), let done = current {
                result.append(done)
                current = nil
            }
        }
        if let current { result.append(current) }
        return result
    }

    // MARK: - Evidence

    struct Evidence: Equatable, Sendable {
        /// How strongly the sentence reads as credits; 0 is ordinary narration.
        var weight = 0
        var opening = 0
        var closing = 0
    }

    private enum Leaning { case opening, closing, either }

    /// Phrases as they come out of `normalised`: lowercase, no accents, no punctuation.
    private static let phrases: [(text: String, weight: Int, leaning: Leaning)] = [
        // English
        ("narrated by", 2, .either), ("read by", 2, .either), ("performed by", 2, .either),
        ("written by", 2, .either), ("produced by", 2, .either), ("directed by", 2, .either),
        ("published by", 2, .either), ("translated by", 2, .either), ("music by", 2, .either),
        ("played by", 2, .either), ("voiced by", 2, .either), ("adapted by", 2, .either),
        ("edited by", 2, .either), ("mixed by", 2, .either), ("mastered by", 2, .either),
        ("sound design", 2, .either), ("additional voices", 2, .either),
        ("executive producer", 2, .either), ("cover art", 2, .either),
        ("unabridged", 2, .opening), ("audible", 1, .either),
        ("this is audible", 2, .either), ("audio presents", 2, .opening),
        ("presents", 1, .opening), ("a production of", 2, .either), ("recorded books", 2, .either),
        ("all rights reserved", 2, .closing), ("copyright", 2, .closing),
        ("you have been listening to", 2, .closing), ("this has been", 2, .closing),
        ("hope you have enjoyed", 2, .closing), ("hope you enjoyed", 2, .closing),
        ("thank you for listening", 2, .closing), ("the end", 1, .closing),
        // French
        ("lu par", 2, .either), ("ecrit par", 2, .either), ("interprete par", 2, .either),
        ("traduit par", 2, .either), ("traduit de", 2, .either), ("produit par", 2, .either),
        ("realise par", 2, .either), ("adapte par", 2, .either),
        ("avec les voix de", 2, .either), ("musique de", 2, .either), ("texte integral", 2, .opening),
        ("presente", 1, .opening), ("une production", 2, .either), ("audiolib", 2, .either),
        ("tous droits reserves", 2, .closing), ("vous venez d ecouter", 2, .closing),
        ("vous avez ecoute", 2, .closing), ("merci d avoir ecoute", 2, .closing),
        ("merci de votre ecoute", 2, .closing), ("fin", 1, .closing)
    ]

    /// What in a sentence reads as credits.
    static func evidence(in sentence: String, metadata: Metadata) -> Evidence {
        let words = normalised(sentence)
        let text = " " + words.joined(separator: " ") + " "
        var result = Evidence()
        for phrase in phrases where text.contains(" " + phrase.text + " ") {
            // "fin" and "the end" only count when they are the whole sentence: inside one they
            // are ordinary words.
            if phrase.weight == 1, phrase.leaning == .closing, words.count > 3 { continue }
            result.weight += phrase.weight
            switch phrase.leaning {
            case .opening: result.opening += phrase.weight
            case .closing: result.closing += phrase.weight
            case .either: break
            }
        }
        // People's names are near proof. The title is not: a book called "Dune" says so often.
        for name in [metadata.author, metadata.narrator].compactMap({ $0 }) where mentions(name, in: words) {
            result.weight += 2
        }
        if let title = metadata.title, normalised(title).count >= 2, mentions(title, in: words) {
            result.weight += 1
        }
        return result
    }

    /// Whether the words of `name` appear in a row in `words`, forgiving one wrong letter in a
    /// long word: recognisers rarely spell a surname the way the cover does.
    static func mentions(_ name: String, in words: [String]) -> Bool {
        let wanted = normalised(name)
        guard !wanted.isEmpty, wanted.joined().count >= 4, words.count >= wanted.count else { return false }
        for offset in 0...(words.count - wanted.count)
        where zip(wanted, words[offset...]).allSatisfy({ isClose($0, $1) }) {
            return true
        }
        return false
    }

    private static func isClose(_ lhs: String, _ rhs: String) -> Bool {
        if lhs == rhs { return true }
        guard min(lhs.count, rhs.count) >= 5, abs(lhs.count - rhs.count) <= 1 else { return false }
        return editDistance(Array(lhs), Array(rhs)) <= 1
    }

    private static func editDistance(_ lhs: [Character], _ rhs: [Character]) -> Int {
        var previous = Array(0...rhs.count)
        for (row, left) in lhs.enumerated() {
            var current = [row + 1]
            for (column, right) in rhs.enumerated() {
                let swap = previous[column] + (left == right ? 0 : 1)
                current.append(min(swap, previous[column + 1] + 1, current[column] + 1))
            }
            previous = current
        }
        return previous[rhs.count]
    }

    /// Lowercase words without accents or punctuation, so "Écrit par" matches "ecrit par" and
    /// "d'écouter" becomes "d", "ecouter".
    static func normalised(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }
}
