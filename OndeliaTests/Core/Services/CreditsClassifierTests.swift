import Foundation
import LibraryModels
import Testing
@testable import Isora

@Suite("Credits classifier")
struct CreditsClassifierTests {
    private let metadata = CreditsClassifier.Metadata(
        title: "Dune Messiah",
        author: "Frank Herbert",
        narrator: "Simon Vance"
    )

    /// Words of `text` from `start`, one every 0.4 s.
    private func words(_ text: String, at start: TimeInterval) -> [CreditsClassifier.Word] {
        text.split(separator: " ").enumerated().map { index, word in
            let begin = start + Double(index) * 0.4
            return CreditsClassifier.Word(text: String(word), start: begin, end: begin + 0.3)
        }
    }

    /// `count` sentences of ordinary narration, one every 5 s from `start`.
    private func narration(_ count: Int, from start: TimeInterval) -> [CreditsClassifier.Word] {
        (0..<count).flatMap { words("He walked back to the house alone.", at: start + Double($0) * 5) }
    }

    @Test("Opening credits run from the start of the audiobook to the first line of the story")
    func openingAtTheStart() throws {
        let spoken = words("Audible presents Dune Messiah.", at: 5)
            + words("Written by Frank Herbert.", at: 8)
            + words("Narrated by Simon Vance.", at: 11)
            + words("Chapter one.", at: 20)
            + narration(10, from: 23)
        let spans = CreditsClassifier.spans(
            in: spoken, window: 0..<120, edges: [0, 600], metadata: metadata, duration: 3600
        )
        let span = try #require(spans.first)
        #expect(spans.count == 1)
        #expect(span.kind == .opening)
        #expect(span.source == .detected)
        #expect(span.start == 0)
        #expect(abs(span.end - 19.8) < 0.01)
        #expect(span.confidence >= CreditsClassifier.confident)
    }

    @Test("Closing credits start at their first line and run to the end of the audiobook")
    func closingAtTheEnd() throws {
        let spoken = narration(20, from: 3425)
            + words("This has been Dune Messiah.", at: 3550)
            + words("Written by Frank Herbert.", at: 3554)
            + words("Copyright 1969.", at: 3558)
            + words("All rights reserved.", at: 3562)
        let spans = CreditsClassifier.spans(
            in: spoken, window: 3420..<3600, edges: [0, 3000], metadata: metadata, duration: 3600
        )
        let span = try #require(spans.first)
        #expect(spans.count == 1)
        #expect(span.kind == .closing)
        #expect(span.start == 3550)
        #expect(span.end == 3600)
        #expect(span.confidence >= CreditsClassifier.confident)
    }

    @Test("Chapters of nothing but credits in the middle of a file are taken whole, by what they say")
    func creditsChaptersInsideAFile() {
        // One audiobook's closing credits, then the next one's opening credits, both in the
        // first half of the file: only the words can tell which is which.
        let spoken = words("This has been a Recorded Books production.", at: 1005)
            + words("Thank you for listening.", at: 1010)
            + words("Audible presents Dune Messiah.", at: 1065)
            + words("Written by Frank Herbert.", at: 1070)
        let spans = CreditsClassifier.spans(
            in: spoken, window: 1000..<1120, edges: [0, 1000, 1060, 1120], metadata: metadata, duration: 4000
        )
        #expect(spans.map(\.kind) == [.closing, .opening])
        #expect(spans.map(\.start) == [1000, 1060])
        #expect(spans.map(\.end) == [1060, 1120])
    }

    /// A credits chapter as a full-cast production reads it: one credit line, a long cast list
    /// that sounds like narration, then the copyright.
    private var castListChapter: [CreditsClassifier.Word] {
        words("You have been listening to Dune Messiah.", at: 1002)
            + narration(15, from: 1010)
            + words("Copyright 1969.", at: 1140)
            + words("All rights reserved.", at: 1144)
    }

    @Test("Without a title to go by, only the two ends of a cast list chapter are credits")
    func castListUntitled() {
        let spans = CreditsClassifier.spans(
            in: castListChapter, window: 1000..<1160, edges: [0, 1000, 1160], metadata: metadata, duration: 4000
        )
        #expect(spans.map(\.kind) == [.opening, .closing])
        #expect(spans.map(\.start) == [1000, 1140])
    }

    @Test("A chapter titled credits is credits from end to end once its words agree")
    func castListTitled() throws {
        let titled = [CreditsClassifier.Titled(range: 1000..<1160, kind: .closing)]
        let spans = CreditsClassifier.spans(
            in: castListChapter, window: 1000..<1160, edges: [0, 1000, 1160], titled: titled,
            metadata: metadata, duration: 4000
        )
        let span = try #require(spans.first)
        #expect(spans.count == 1)
        #expect(span.kind == .closing)
        #expect(span.start == 1000)
        #expect(span.end == 1160)
        #expect(span.confidence >= CreditsClassifier.confident)
    }

    @Test("A title alone is not enough")
    func titledWithoutWords() {
        let titled = [CreditsClassifier.Titled(range: 1000..<1160, kind: .closing)]
        let spans = CreditsClassifier.spans(
            in: narration(15, from: 1010), window: 1000..<1160, edges: [0, 1000, 1160], titled: titled,
            metadata: metadata, duration: 4000
        )
        #expect(spans.isEmpty)
    }

    @Test("A credit phrase in the middle of the story is the story")
    func mentionInsideAChapter() {
        let spoken = narration(10, from: 2)
            + words("The letter was written by Frank Herbert.", at: 60)
            + narration(10, from: 70)
        let spans = CreditsClassifier.spans(
            in: spoken, window: 0..<600, edges: [0, 600], metadata: metadata, duration: 3600
        )
        #expect(spans.isEmpty)
    }

    @Test("A lone weak line is not enough")
    func weakEvidence() {
        let spoken = narration(20, from: 3425) + words("The end.", at: 3550)
        let spans = CreditsClassifier.spans(
            in: spoken, window: 3420..<3600, edges: [0, 3000], metadata: metadata, duration: 3600
        )
        #expect(spans.isEmpty)
    }

    @Test("Nothing is claimed about an edge that was not recognised")
    func unknownEdge() {
        // The window starts mid-chapter: the credit line at its start has no edge to lean on.
        let spoken = words("Narrated by Simon Vance.", at: 302) + narration(10, from: 310)
        let spans = CreditsClassifier.spans(
            in: spoken, window: 300..<420, edges: [0, 3000], metadata: metadata, duration: 3600
        )
        #expect(spans.isEmpty)
    }

    @Test("Evidence reads through accents, punctuation and a misspelt name")
    func evidence() {
        let french = CreditsClassifier.Metadata(title: nil, author: nil, narrator: "Guillaume Gallienne")
        #expect(CreditsClassifier.evidence(in: "Lu par Guillaume Gallienne.", metadata: french).weight == 4)
        #expect(CreditsClassifier.evidence(in: "Vous venez d'écouter Dune.", metadata: french).closing == 2)
        #expect(CreditsClassifier.mentions("Frank Herbert", in: ["by", "frank", "herbet"]))
        #expect(!CreditsClassifier.mentions("Frank Herbert", in: ["frank", "sinatra"]))
        #expect(CreditsClassifier.evidence(in: "The end.", metadata: metadata).weight == 1)
        #expect(CreditsClassifier.evidence(in: "He reached the end of the road.", metadata: metadata).weight == 0)
        #expect(CreditsClassifier.evidence(in: "He walked back to the house alone.", metadata: metadata).weight == 0)
    }

    @Test("Sentences end on punctuation and on silence")
    func sentences() {
        let spoken = words("Chapter one. It was", at: 0) + words("late", at: 10)
        #expect(CreditsClassifier.sentences(from: spoken).map(\.text) == ["Chapter one.", "It was", "late"])
    }
}

@Suite("Credits candidates")
struct CreditsCandidatesTests {
    private let chapters = [
        CreditsCandidates.Chapter(title: "Opening Credits", range: 0..<30),
        CreditsCandidates.Chapter(title: "Chapter 1", range: 30..<2000),
        CreditsCandidates.Chapter(title: "Chapter 2", range: 2000..<3900),
        CreditsCandidates.Chapter(title: "Closing Credits", range: 3900..<4000)
    ]

    @Test("The two ends of the audiobook and its credits chapters are heard, merged")
    func windows() {
        let windows = CreditsCandidates.windows(chapters: chapters, duration: 4000, cap: 3600)
        #expect(windows == [0..<120, 3820..<4000])
    }

    @Test("Short chapters anywhere are heard in full")
    func shortChapters() {
        let chapters = [
            CreditsCandidates.Chapter(title: "01", range: 0..<1000),
            CreditsCandidates.Chapter(title: "02", range: 1000..<1060),
            CreditsCandidates.Chapter(title: "03", range: 1060..<4000)
        ]
        let windows = CreditsCandidates.windows(chapters: chapters, duration: 4000, cap: 3600)
        #expect(windows == [0..<120, 1000..<1060, 3820..<4000])
    }

    @Test("Under a tight cap, chapters titled like credits come first")
    func cap() {
        let windows = CreditsCandidates.windows(chapters: chapters, duration: 4000, cap: 40)
        #expect(windows == [0..<30])
    }

    @Test("Titles hint at credits in English and French, and an introduction is not credits")
    func hints() {
        #expect(CreditsCandidates.hintsAtCredits("06 - Closing Credits"))
        #expect(CreditsCandidates.hintsAtCredits("Générique de fin"))
        #expect(!CreditsCandidates.hintsAtCredits("Introduction"))
        #expect(!CreditsCandidates.hintsAtCredits("Chapter 4"))
        #expect(CreditsCandidates.kind(ofTitle: "06 - Closing Credits") == .closing)
        #expect(CreditsCandidates.kind(ofTitle: "00 - Opening Credits") == .opening)
        #expect(CreditsCandidates.kind(ofTitle: "Générique de fin") == .closing)
        #expect(CreditsCandidates.kind(ofTitle: "Credits") == nil)
    }

    @Test("A dedication or an epigraph around the book is credits by its title, not one inside the story")
    func asides() {
        let chapters = [
            CreditsCandidates.Chapter(title: "2. Dedication", range: 20..<27),
            CreditsCandidates.Chapter(title: "Épigraphe", range: 27..<47),
            CreditsCandidates.Chapter(title: "Prologue", range: 47..<900),
            CreditsCandidates.Chapter(title: "Dedication", range: 9000..<9100),
            CreditsCandidates.Chapter(title: "Acknowledgements", range: 19_800..<20_000)
        ]
        let titled = CreditsCandidates.titled(in: chapters, duration: 20_000)
        #expect(titled.map(\.range) == [20..<27, 27..<47, 19_800..<20_000])
        #expect(titled.map(\.kind) == [.opening, .opening, .closing])

        let words = "To Anna who waited".split(separator: " ").enumerated().map {
            CreditsClassifier.Word(text: String($1), start: 21 + Double($0), end: 21.5 + Double($0))
        }
        let spans = CreditsClassifier.spans(
            in: words, window: 0..<120, edges: chapters.map(\.range.lowerBound), titled: titled,
            metadata: .init(), duration: 20_000
        )
        #expect(spans.map(\.range) == [20..<27, 27..<47])
        #expect(spans.allSatisfy { $0.kind == .opening && $0.isSure })
    }
}

@Suite("Credits detector")
struct CreditsDetectorTests {
    @Test("The stretches ahead of the playhead are heard first, then the ones behind")
    func order() {
        let windows: [Range<TimeInterval>] = [0..<120, 1000..<1060, 3820..<4000]
        #expect(CreditsDetector.ordered(windows, from: 0) == windows)
        #expect(CreditsDetector.ordered(windows, from: 1030) == [1000..<1060, 3820..<4000, 0..<120])
        #expect(CreditsDetector.ordered(windows, from: 2000) == [3820..<4000, 0..<120, 1000..<1060])
    }

    @Test("Playback acts on the listener's marks and on sure detections only")
    func sureness() {
        let mark = CreditsSpan(id: UUID(), start: 0, end: 10, kind: .opening)
        let sure = CreditsSpan(id: UUID(), start: 0, end: 10, kind: .opening, source: .detected, confidence: 0.9)
        let unsure = CreditsSpan(id: UUID(), start: 0, end: 10, kind: .opening, source: .detected, confidence: 0.5)
        #expect(mark.isSure)
        #expect(sure.isSure)
        #expect(!unsure.isSure)
    }
}
