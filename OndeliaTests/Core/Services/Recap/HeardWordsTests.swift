import Foundation
import FoundationModels
@testable import Isora
import Testing

@Suite("The words heard, kept in blocks")
@MainActor
struct HeardWordsTests {
    /// Says where each block starts, and remembers what it was asked.
    @MainActor
    private final class Recogniser {
        var asked: [Range<TimeInterval>] = []
        var most = 0
        var failing: Set<TimeInterval> = []
        private var busy = 0

        func hear(_ block: Range<TimeInterval>) async throws -> [TranscriptionSegment] {
            asked.append(block)
            busy += 1
            most = max(most, busy)
            defer { busy -= 1 }
            // The first ones take the longest: they come back in another order.
            try await Task.sleep(for: .milliseconds(block.lowerBound < 300 ? 60 : 10))
            if failing.remove(block.lowerBound) != nil { throw RecapFailure.unheard }
            return [TranscriptionSegment(text: " \(Int(block.lowerBound))", start: block.lowerBound, end: block.lowerBound + 1)]
        }
    }

    private let recogniser = Recogniser()
    private let words = HeardWords(of: UUID(), in: .temporaryDirectory.appending(path: "heard-\(UUID().uuidString)"))

    private func hear(_ range: Range<TimeInterval>, atOnce width: Int = 3, in language: String = "fr") async throws -> String {
        try await words.hear(range, in: language, atOnce: width, with: recogniser.hear)
    }

    @Test("Five minutes each, the last one a little longer rather than a few seconds alone")
    func blocks() {
        #expect(HeardWords.blocks(of: 100..<750) == [100..<400, 400..<700, 700..<750])
        #expect(HeardWords.blocks(of: 0..<605) == [0..<300, 300..<605])
        #expect(HeardWords.blocks(of: 0..<620) == [0..<300, 300..<600, 600..<620])
        #expect(HeardWords.blocks(of: 5..<5).isEmpty)
    }

    @Test("Several at once, in the order they are told")
    func parallel() async throws {
        #expect(try await hear(0..<1_500) == "0 300 600 900 1200")
        #expect(recogniser.most == 3)
    }

    @Test("What was heard is not heard again, unless in another language")
    func keeps() async throws {
        _ = try await hear(0..<600)
        #expect(try await hear(0..<900) == "0 300 600")
        #expect(recogniser.asked.count == 3)
        _ = try await hear(0..<300, in: "en")
        #expect(recogniser.asked.count == 4)
        words.forget()
        _ = try await hear(0..<900)
        #expect(recogniser.asked.count == 7)
    }

    @Test("Whatever it was cut in, a stretch is told whole or not at all, each word once")
    func anyCut() async throws {
        func word(_ time: TimeInterval) -> TranscriptionSegment { TranscriptionSegment(text: " \(Int(time))", start: time, end: time + 1) }
        // The chapters of the notes, then a window of the transcript over the end of the second one.
        words.keep([word(0), word(200)], of: 0..<250.4, in: "fr")
        words.keep([word(250.4), word(500)], of: 250.4..<550.4, in: "fr")
        words.keep([word(500), word(560), word(1_100)], of: 450..<1_200, in: "fr")
        #expect(words.words(in: 100..<600, language: "fr")?.map(\.start) == [200, 250.4, 500, 560])
        #expect(words.words(in: 0..<1_300, language: "fr") == nil)
        #expect(words.words(in: 0..<200, language: "en") == nil)
        #expect(words.language == "fr")
        // The notes do not hear again what the transcript did.
        #expect(try await hear(600..<1_200) == "1100")
        #expect(recogniser.asked.isEmpty)
        #expect([TranscriptionSegment(text: "Then", start: 3, end: 4)].moved(by: 10) == [
            TranscriptionSegment(text: " Then", start: 13, end: 14)
        ])
    }

    @Test("One that fails among others gets another try, alone; then what was heard is still kept")
    func fails() async throws {
        recogniser.failing = [300]
        #expect(try await hear(0..<900) == "0 300 600")
        #expect(recogniser.asked.count == 4)

        recogniser.failing = [1_200]
        await #expect(throws: RecapFailure.unheard) { try await hear(900..<1_500, atOnce: 1) }
        #expect(try await hear(900..<1_500, atOnce: 1) == "900 1200")
        #expect(recogniser.asked.filter { $0.lowerBound == 900 }.count == 1)
    }
}

@Suite("Why the on-device model gave no answer")
struct DeviceModelFailureTests {
    @Test("Told to wait is not told no, on either system")
    func reads() {
        let context = LanguageModelSession.GenerationError.Context(debugDescription: "")
        #expect(DeviceModelFailure(LanguageModelSession.GenerationError.rateLimited(context)) == .later)
        #expect(DeviceModelFailure(LanguageModelSession.GenerationError.exceededContextWindowSize(context)) == .tooLong)
        #expect(DeviceModelFailure(CancellationError()) == nil)
        guard #available(iOS 27.0, *) else { return }
        #expect(DeviceModelFailure(LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: ""))) == .later)
        #expect(DeviceModelFailure(
            LanguageModelError.contextSizeExceeded(.init(contextSize: 1, tokenCount: 2, debugDescription: ""))
        ) == .tooLong)
        #expect(DeviceModelFailure(LanguageModelError.guardrailViolation(.init(debugDescription: ""))) == .refused)
        #expect(DeviceModelFailure(LanguageModelSession.Error.concurrentRequests) == .later)
    }
}

@Suite("Hearing a few things at a time")
@MainActor
struct TurnstileTests {
    @Test("Never more than its limit, in order; one at a time once it was too many")
    func passes() async throws {
        let turnstile = Turnstile(3)
        var (inside, most, order) = (0, 0, [Int]())
        func pass(_ index: Int) async throws {
            try await turnstile.enter()
            defer { turnstile.leave() }
            order.append(index)
            inside += 1
            most = max(most, inside)
            try await Task.sleep(for: .milliseconds(10))
            inside -= 1
        }
        func passAll() async throws {
            let all = (0..<8).map { index in Task { try await pass(index) } }
            for one in all { try await one.value }
        }
        try await passAll()
        #expect(most == 3)
        // Those let in at the same moment may start in either order.
        #expect(order.sorted() == Array(0..<8))
        #expect(order.enumerated().allSatisfy { abs($0.offset - $0.element) < 3 })
        turnstile.narrow()
        (most, order) = (0, [])
        try await passAll()
        #expect(most == 1)
        #expect(order.count == 8)
    }

    @Test("Cancelled while it waits, one leaves its place to those behind it")
    func cancelled() async throws {
        let turnstile = Turnstile(1)
        try await turnstile.enter()
        let waiting = (0..<2).map { _ in Task { try await turnstile.enter() } }
        for _ in 0..<20 { await Task.yield() }
        waiting[0].cancel()
        turnstile.leave()
        await #expect(throws: CancellationError.self) { try await waiting[0].value }
        try await waiting[1].value
    }
}
