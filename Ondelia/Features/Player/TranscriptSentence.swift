import Foundation

/// A run of words the recogniser timed, grouped into something readable.
///
/// `SpeechTranscriber` hands back one segment per word, which is the right resolution for
/// seeking and the wrong one for reading: a thousand separate views per chapter, none of them
/// a sentence. Words are gathered into sentences here, keeping the first word's start and the
/// last word's end so a tap still lands where it should.
///
/// Times are shifted by `offset` at grouping time: the recogniser sees one chapter file and
/// counts from zero, while the player counts from the start of the book. Without the shift a
/// tap on chapter two seeks back into chapter one, and nothing ever highlights.
struct TranscriptSentence: Identifiable, Equatable {
    /// Sentences never share a start, and a stable id is what keeps the rows in place: a fresh
    /// UUID per grouping made every playback tick rebuild the list and re-target the scroll.
    var id: TimeInterval { start }
    let text: String
    let start: TimeInterval
    let end: TimeInterval
    var words: [Word] = []

    /// One word as it is written, its spaces included, and when it is said.
    struct Word: Equatable {
        let text: String
        let start: TimeInterval
    }

    func contains(_ time: TimeInterval) -> Bool { time >= start && time < end }

    static func group(
        _ segments: [TranscriptionSegment],
        maxWords: Int = 24,
        offset: TimeInterval = 0
    ) -> [TranscriptSentence] {
        var sentences: [TranscriptSentence] = []
        var words: [TranscriptionSegment] = []

        func flush() {
            guard let first = words.first, let last = words.last else { return }
            let text = words.map(\.text).joined().trimmingCharacters(in: .whitespaces)
            if !text.isEmpty {
                sentences.append(
                    TranscriptSentence(
                        text: text, start: first.start + offset, end: last.end + offset,
                        words: words.map { Word(text: $0.text, start: $0.start + offset) }
                    )
                )
            }
            words.removeAll()
        }

        for segment in segments {
            words.append(segment)
            let ended = segment.text.trimmingCharacters(in: .whitespaces).last.map { ".!?…".contains($0) } ?? false
            if ended || words.count >= maxWords { flush() }
        }
        flush()
        return sentences
    }
}

extension TranscriptSentence {
    /// The same with the names the listener put right. Each goes on the first of the words it was heard as, so the
    /// others are still said when they were.
    func applying(_ fixes: [NameFix]) -> TranscriptSentence {
        let fixed = fixes.reduce(words) { words, fix in Self.applying(fix, to: words) }
        guard fixed != words else {
            let text = words.isEmpty ? fixes.applied(to: text) : text
            return text == self.text ? self : TranscriptSentence(text: text, start: start, end: end, words: words)
        }
        return TranscriptSentence(
            text: fixed.map(\.text).joined().trimmingCharacters(in: .whitespaces), start: start, end: end, words: fixed
        )
    }

    private static func applying(_ fix: NameFix, to words: [Word]) -> [Word] {
        let text = words.map(\.text).joined()
        guard let expression = fix.expression else { return words }
        var words = words.map { (text: $0.text as NSString, start: $0.start) }
        // From the end: what is before a name keeps its place.
        for match in expression.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).reversed()
        where (text as NSString).substring(with: match.range) != fix.written {
            var written: String? = fix.written
            var place = 0
            for index in words.indices {
                let word = words[index].text
                let part = NSIntersectionRange(match.range, NSRange(location: place, length: word.length))
                place += word.length
                guard part.length > 0 else { continue }
                let range = NSRange(location: part.location - (place - word.length), length: part.length)
                words[index].text = word.replacingCharacters(in: range, with: written ?? "") as NSString
                written = nil
            }
        }
        return words.filter { $0.text.length > 0 }.map { Word(text: $0.text as String, start: $0.start) }
    }
}

extension Array where Element == TranscriptSentence {
    /// The sentence being spoken at `time`, or the last one that started before it. Binary
    /// search: sentences are in start order, and this runs four times a second on a list that
    /// can hold every sentence of a single-file book.
    func sentenceID(at time: TimeInterval) -> TranscriptSentence.ID? {
        var low = 0
        var high = count
        while low < high {
            let mid = (low + high) / 2
            if self[mid].start <= time { low = mid + 1 } else { high = mid }
        }
        return low > 0 ? self[low - 1].id : nil
    }

    /// Every occurrence of `query`, in reading order.
    func matches(of query: String) -> [TranscriptMatch] {
        flatMap { sentence in
            sentence.text.ranges(ofCaseInsensitive: query).indices.map {
                TranscriptMatch(sentenceID: sentence.id, occurrence: $0)
            }
        }
    }
}

/// One occurrence of a search: its sentence, and which occurrence in that sentence (from 0).
struct TranscriptMatch: Equatable {
    let sentenceID: TranscriptSentence.ID
    let occurrence: Int
}

extension String {
    /// Every case-insensitive occurrence of `query`, without overlaps.
    func ranges(ofCaseInsensitive query: String) -> [Range<String.Index>] {
        guard !query.isEmpty else { return [] }
        var ranges: [Range<String.Index>] = []
        var start = startIndex
        while let range = range(of: query, options: .caseInsensitive, range: start..<endIndex) {
            ranges.append(range)
            start = range.upperBound
        }
        return ranges
    }
}
