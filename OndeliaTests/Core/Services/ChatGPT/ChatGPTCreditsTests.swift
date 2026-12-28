import Foundation
@testable import Isora
import LibraryModels
import Synchronization
import Testing

@Suite("ChatGPT: the credits, among what this device heard")
struct ChatGPTCreditsTests {
    private let metadata = CreditsClassifier.Metadata(
        title: "La sombra del viento", author: "Carlos Ruiz Zafón", narrator: "Jordi Brau"
    )
    private let duration: TimeInterval = 3600

    /// One sentence every 5 s from `start`, each 2.3 s long.
    private func words(_ sentences: [String], from start: TimeInterval) -> [CreditsClassifier.Word] {
        sentences.enumerated().flatMap { line, text in
            text.split(separator: " ").enumerated().map { index, word in
                let begin = start + Double(line) * 5 + Double(index) * 0.4
                return CreditsClassifier.Word(text: String(word), start: begin, end: begin + 0.3)
            }
        }
    }

    private func story(_ count: Int) -> [String] { Array(repeating: "Volvió solo a la casa vacía.", count: count) }

    private func passages(
        _ words: [CreditsClassifier.Word], in window: Range<TimeInterval>, chapters: [CreditsCandidates.Chapter] = []
    ) -> [ChatGPTCredits.Passage] {
        ChatGPTCredits.passages(in: words, window: window, chapters: chapters, duration: duration)
    }

    private func spans(_ answer: String, in passages: [ChatGPTCredits.Passage]) throws -> [CreditsSpan] {
        try ChatGPTCredits.spans(from: answer, in: passages, duration: duration)
    }

    /// The opening of an audiobook in a language `CreditsClassifier` knows no phrase of.
    private var opening: [ChatGPTCredits.Passage] {
        passages(words(["Editorial Planeta les ofrece.", "Leído en estudio."] + story(10), from: 4), in: 0..<120)
    }

    @Test("It points at lines, and this device says when they start and end")
    func opening() async throws {
        let asked = Mutex<ChatGPTAPI.Question?>(nil)
        let found = try await ChatGPTCredits { question in
            asked.withLock { $0 = question }
            return #"{"credits": [{"first": 1, "last": 2, "kind": "opening"}]}"#
        }.spans(in: opening, metadata: metadata, duration: duration)

        let span = try #require(found.first)
        #expect(found.count == 1)
        #expect(span.kind == .opening)
        #expect(span.source == .detected)
        #expect(span.isSure)
        // From the music before the first word to the first line of the story.
        #expect(span.start == 0)
        #expect(abs(span.end - 13.8) < 0.01)

        let question = try #require(asked.withLock { $0 })
        let text = try #require(question.messages.first?.text)
        for line in [
            "Title: La sombra del viento", "Author: Carlos Ruiz Zafón", "Read by: Jordi Brau",
            "## The start of the audiobook\n1. Editorial Planeta les ofrece.\n2. Leído en estudio.\n3. Volvió"
        ] { #expect(text.contains(line)) }
        #expect(!question.searches)
    }

    @Test("Closing credits run to the end of the audiobook, whatever came before what was heard")
    func closing() throws {
        let heard = passages(words(story(5) + ["Han escuchado una novela.", "Gracias."], from: 3500), in: 3420..<3600)
        let span = try #require(try spans(#"{"credits": [{"first": 6, "last": 7, "kind": "closing"}]}"#, in: heard).first)
        #expect(span.kind == .closing)
        #expect(span.start == 3525)
        #expect(span.end == 3600)
        let text = ChatGPTCredits.message(for: heard, metadata: metadata, duration: duration)
        #expect(text.contains("## The end of the audiobook\n…\n1. "))
    }

    @Test("A mistake never skips the story: lines away from any edge, too many of them, or that do not exist")
    func mistakes() throws {
        let middle = passages(words(story(24), from: 0), in: 0..<120)
        #expect(try spans(#"{"credits": [{"first": 14, "last": 15, "kind": "opening"}]}"#, in: middle).isEmpty)
        let long = passages(words(story(70), from: 0), in: 0..<360)
        #expect(try spans(#"{"credits": [{"first": 1, "last": 68, "kind": "opening"}]}"#, in: long).isEmpty)
        for run in [
            #""first": 40, "last": 50"#, #""first": 2, "last": 1"#, #""first": -3, "last": 0"#,
            #""first": 9223372036854775807, "last": 9223372036854775807"#
        ] { #expect(try spans("{\"credits\": [{\(run), \"kind\": \"opening\"}]}", in: opening).isEmpty) }
        #expect(try spans(#"{"credits": []}"#, in: opening).isEmpty)
    }

    @Test("What is not an answer is a failure, not an audiobook without credits")
    func unreadable() async {
        for text in ["There are none.", #"{"say": "None."}"#] {
            #expect(throws: ChatGPTFailure.unreadable) { try spans(text, in: opening) }
        }
        await #expect(throws: ChatGPTFailure.limitReached) {
            try await ChatGPTCredits { _ in throw ChatGPTFailure.limitReached }
                .spans(in: opening, metadata: metadata, duration: duration)
        }
    }

    @Test("Credits that go on over two chapters are cut where the second starts")
    func overChapters() throws {
        let chapters = [("Uno", 0.0..<3300), ("Créditos", 3300..<3330), ("Fin", 3330..<3600)].map {
            CreditsCandidates.Chapter(title: $0.0, range: $0.1)
        }
        let heard = passages(
            words(["Fin de la obra.", "Sonido de Ana.", "Gracias.", "Hasta pronto."], from: 3320),
            in: 3300..<3600, chapters: chapters
        )
        #expect(heard.map(\.asked.count) == [2, 2])
        let found = try spans(#"{"credits": [{"first": 1, "last": 4, "kind": "closing"}]}"#, in: heard)
        #expect(found.map(\.range) == [3300..<3330, 3330..<3600])
    }

    @Test("A chapter called credits is taken whole once a line of it is, away from its edges too")
    func namedCredits() throws {
        func found(_ title: String, _ answer: String) throws -> [CreditsSpan] {
            let chapters = [("Uno", 0.0..<1000), (title, 1000..<1240), ("Tres", 1240..<3600)].map {
                CreditsCandidates.Chapter(title: $0.0, range: $0.1)
            }
            return try spans(answer, in: passages(words(story(48), from: 1000), in: 1000..<1240, chapters: chapters))
        }
        let middle = #"{"credits": [{"first": 20, "last": 22, "kind": "opening"}, {"first": 30, "last": 31, "kind": "opening"}]}"#
        let whole = try found("06 - Closing Credits", middle)
        #expect(whole.map(\.range) == [1000..<1240])
        #expect(whole.first?.kind == .closing)
        #expect(try found("06 - Closing Credits", #"{"credits": []}"#).isEmpty)
        // These may go on with the story: only the lines it points at.
        #expect(try found("Opening", middle).isEmpty)
        #expect(try found("Opening", #"{"credits": [{"first": 1, "last": 2, "kind": "opening"}]}"#).first?.end == 1009.8)
    }

    @Test("What this device was sure of stays where ChatGPT says nothing, and gives way where it does")
    func neverFewer() {
        func span(_ range: Range<TimeInterval>, _ confidence: Double = 0.9) -> CreditsSpan {
            CreditsSpan(id: UUID(), start: range.lowerBound, end: range.upperBound, kind: .closing, source: .detected, confidence: confidence)
        }
        let merged = ChatGPTCredits.merged([span(0..<30)], with: [span(0..<45), span(900..<1100), span(2000..<2010, 0.5)])
        #expect(merged.map(\.range) == [0..<30, 900..<1100])
    }

    @Test("Inside the audiobook, only what is near the ends of a chapter is sent, unless its title says credits")
    func reach() throws {
        func heard(_ title: String) throws -> ChatGPTCredits.Passage {
            let chapters = [("Uno", 0.0..<1000), (title, 1000..<1240), ("Tres", 1240..<3600)].map {
                CreditsCandidates.Chapter(title: $0.0, range: $0.1)
            }
            return try #require(passages(words(story(48), from: 1000), in: 1000..<1240, chapters: chapters).first)
        }
        let plain = try heard("Dos")
        #expect(plain.asked.count == 24)
        let text = ChatGPTCredits.message(for: [plain], metadata: metadata, duration: duration)
        #expect(text.contains("## 28% into the audiobook, in the chapter \"Dos\"\n1. "))
        #expect(text.contains("\n12. Volvió solo a la casa vacía.\n…\n13. Volvió"))
        #expect(try heard("Closing Credits").asked.count == 48)

        // The numbers still lead to the right sentences after what was left out.
        let span = try #require(try spans(#"{"credits": [{"first": 23, "last": 24, "kind": "closing"}]}"#, in: [plain]).first)
        #expect(span.range == 1230..<1240)
    }

    @Test("A very long text takes several questions, each with numbers of its own")
    func batches() async throws {
        let long = String(repeating: "a", count: ChatGPTCredits.textLimit * 2 / 3) + "."
        let heard = [0.0, 100, 200].map { start in
            ChatGPTCredits.Passage(
                stretch: .init(
                    range: start..<(start + 100), startKnown: true, endKnown: true,
                    sentences: [
                        .init(text: long, start: start + 1, end: start + 9),
                        .init(text: "Sí.", start: start + 50, end: start + 90)
                    ]
                ),
                chapter: nil, asked: [0, 1]
            )
        }
        let questions = Mutex(0)
        let found = try await ChatGPTCredits { _ in
            questions.withLock { $0 += 1 }
            return #"{"credits": [{"first": 1, "last": 1, "kind": "opening"}]}"#
        }.spans(in: heard, metadata: metadata, duration: duration)
        #expect(questions.withLock { $0 } == 3)
        #expect(found.map(\.start) == [0, 100, 200])
    }
}
