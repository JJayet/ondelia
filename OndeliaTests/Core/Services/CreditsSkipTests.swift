import Foundation
import LibraryModels
import Testing
@testable import Isora

struct CreditsSkipTests {
    private func span(_ start: Double, _ end: Double, _ kind: CreditsSpan.Kind = .closing) -> CreditsSpan {
        CreditsSpan(id: UUID(), start: start, end: end, kind: kind)
    }

    private func decide(
        _ previous: Double,
        _ current: Double,
        _ spans: [CreditsSpan],
        held: Set<UUID> = [],
        duration: Double = 1000
    ) -> CreditsSkip.Decision? {
        CreditsSkip.decision(from: previous, to: current, spans: spans, held: held, duration: duration)
    }

    @Test("Playback running into credits jumps to their end")
    func skipsOnEntry() {
        let credits = span(100, 160)

        #expect(decide(99.9, 100.15, [credits]) == .skip(to: 160, spans: [credits]))
    }

    @Test("A book resumed right at the start of credits skips them")
    func skipsWhenResumedAtTheStart() {
        let credits = span(100, 160)

        #expect(decide(100, 100.25, [credits]) == .skip(to: 160, spans: [credits]))
    }

    @Test("Credits at the very start of the audiobook are skipped")
    func skipsAtTheStartOfTheBook() {
        let credits = span(0, 45, .opening)

        #expect(decide(0, 0.25, [credits]) == .skip(to: 45, spans: [credits]))
    }

    @Test("Playback outside credits, or already well inside them, is left alone")
    func ignoresPositionsNotEntering() {
        let credits = span(100, 160)

        #expect(decide(50, 50.25, [credits]) == nil)
        #expect(decide(130, 130.25, [credits]) == nil)
        #expect(decide(160, 160.25, [credits]) == nil)
    }

    @Test("A seek landing in credits is the listener's choice")
    func ignoresSeeks() {
        let credits = span(100, 160)

        #expect(decide(20, 100.1, [credits]) == nil)
        #expect(decide(300, 100.1, [credits]) == nil)
    }

    @Test("Held credits play through")
    func ignoresHeldSpans() {
        let credits = span(100, 160)

        #expect(decide(99.9, 100.15, [credits], held: [credits.id]) == nil)
    }

    @Test("Closing credits followed at once by opening ones are skipped together")
    func skipsARunOfSpans() {
        let closing = span(100, 160)
        let opening = span(160.4, 200, .opening)
        let later = span(500, 520)

        #expect(decide(99.9, 100.15, [closing, opening, later]) == .skip(to: 200, spans: [closing, opening]))
    }

    @Test("Credits that run to the end stop just short of it, so the audiobook finishes itself")
    func stopsShortOfTheEnd() {
        let credits = span(940, 1000)

        #expect(decide(939.9, 940.15, [credits]) == .skip(to: 1000 - CreditsSkip.endMargin, spans: [credits]))
    }

    @Test("Credits already almost over are not worth a jump")
    func ignoresATail() {
        let credits = span(100, 100.4)

        #expect(decide(99.9, 100.15, [credits]) == nil)
    }

    @Test("Non-finite positions decide nothing")
    func ignoresNonFinitePositions() {
        let credits = span(100, 160)

        #expect(decide(.nan, 100.1, [credits]) == nil)
        #expect(decide(99.9, .infinity, [credits]) == nil)
    }
}

struct CreditsSpanTests {
    private func span(
        _ start: Double,
        _ end: Double,
        source: CreditsSpan.Source = .detected,
        confidence: Double = 1,
        dismissed: Bool = false
    ) -> CreditsSpan {
        CreditsSpan(
            id: UUID(), start: start, end: end, kind: .opening,
            source: source, confidence: confidence, isDismissed: dismissed
        )
    }

    @Test("A span covers a chapter when it takes up all of it, give or take a second")
    func coversAChapter() {
        let spans = [span(99.5, 160.6)]

        #expect(spans.covering(100..<160) != nil)
        #expect(spans.covering(100..<300) == nil)
        #expect(spans.covering(40..<160) == nil)
    }

    @Test("The span under a position ends before its end")
    func findsTheSpanAtAPosition() {
        let spans = [span(100, 160)]

        #expect(spans.span(at: 100) != nil)
        #expect(spans.span(at: 159.9) != nil)
        #expect(spans.span(at: 160) == nil)
    }

    @Test("Dismissed and empty spans are dropped, the rest come in start order")
    func valuesDropDismissed() {
        let kept = span(200, 220)
        let first = span(10, 20)

        let values = CreditsStore.values(of: [kept, span(50, 60, dismissed: true), span(70, 70), first])

        #expect(values.map(\.id) == [first.id, kept.id])
    }

    @Test("Of two overlapping spans the listener's wins, else the surer one")
    func valuesResolveOverlaps() {
        let listener = span(100, 160, source: .listener, confidence: 1)
        let detected = span(95, 150, confidence: 0.9)
        let sure = span(300, 340, confidence: 0.9)
        let unsure = span(310, 350, confidence: 0.6)

        let values = CreditsStore.values(of: [detected, listener, unsure, sure])

        #expect(values.map(\.id) == [listener.id, sure.id])
    }

    // MARK: - Ahead of time

    private func upcoming(
        _ current: Double, rate: Double = 1, _ spans: [CreditsSpan], held: Set<UUID> = []
    ) -> CreditsSkip.Decision? {
        CreditsSkip.upcoming(at: current, rate: rate, spans: spans, held: held, duration: 1000)?.decision
    }

    @Test("Credits starting before the next tick are seen coming, whatever the speed")
    func seesCreditsComing() {
        let credits = span(100, 160)

        #expect(upcoming(99.8, [credits]) == .skip(to: 160, spans: [credits]))
        #expect(upcoming(99.5, [credits]) == nil)
        #expect(upcoming(99.5, rate: 2, [credits]) == .skip(to: 160, spans: [credits]))
        #expect(CreditsSkip.upcoming(at: 99.8, rate: 1, spans: [credits], held: [], duration: 1000)?.start == 100)
    }

    @Test("Credits already playing, held, or gone by are not seen coming")
    func ignoresCreditsNotAhead() {
        let credits = span(100, 160)

        #expect(upcoming(100, [credits]) == nil)
        #expect(upcoming(170, [credits]) == nil)
        #expect(upcoming(99.8, [credits], held: [credits.id]) == nil)
    }
}
