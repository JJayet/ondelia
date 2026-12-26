import Foundation
@testable import Isora
import LibraryModels
import Testing

@Suite("The credits kept of an audiobook")
@MainActor
struct CreditsStoreTests {
    private let store = CreditsStore(store: .inMemory())
    private let audiobook = UUID()
    private let window: Range<TimeInterval> = 0..<120

    private func detect(_ ranges: Range<TimeInterval>..., kind: CreditsSpan.Kind = .opening) {
        store.replaceDetected(in: window, with: ranges.map {
            CreditsSpan(id: UUID(), start: $0.lowerBound, end: $0.upperBound, kind: kind, source: .detected, confidence: 0.9)
        }, for: audiobook, detectorVersion: 1)
    }

    @Test("Found again, credits are the same ones with better bounds: those the listener chose to hear stay chosen")
    func foundAgain() throws {
        detect(0..<20)
        let first = try #require(store.spans(for: audiobook).first)
        detect(0..<32)
        let second = try #require(store.spans(for: audiobook).first)
        #expect(second.id == first.id)
        #expect(second.range == 0..<32)
        #expect(store.spans(for: audiobook).count == 1)
    }

    @Test("What the last look did not find again goes, and what the listener decided stays")
    func replaced() {
        detect(0..<20, 100..<110)
        store.unmark(100..<110, in: audiobook)
        store.mark(60..<80, as: .closing, in: audiobook)
        detect(50..<70, 100..<112)
        #expect(store.spans(for: audiobook).map(\.range) == [60..<80])
        detect()
        #expect(store.spans(for: audiobook).map(\.range) == [60..<80])
    }

    @Test("Opening credits do not turn into closing ones")
    func otherKind() throws {
        detect(0..<20)
        let first = try #require(store.spans(for: audiobook).first)
        detect(0..<20, kind: .closing)
        let second = try #require(store.spans(for: audiobook).first)
        #expect(second.kind == .closing)
        #expect(second.id != first.id)
    }
}
