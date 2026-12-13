import Foundation
import Testing
@testable import Isora

struct ChapterListItemTests {
    private func items(_ spans: [(Double, Double)]) -> [ChapterListItem] {
        spans.enumerated().map { index, span in
            ChapterListItem(id: UUID(), number: index + 1, title: nil, startTime: span.0, endTime: span.1)
        }
    }

    @Test("The current chapter is the one around the position")
    func currentContainsPosition() {
        let chapters = items([(0, 10), (10, 20), (20, 30)])

        #expect(chapters.current(at: 0)?.number == 1)
        #expect(chapters.current(at: 10)?.number == 2)
        #expect(chapters.current(at: 19.9)?.number == 2)
    }

    @Test("Past the last chapter's end, or in a gap, the last one started is current")
    func currentFallsBackToLastStarted() {
        let chapters = items([(0, 10), (15, 20)])

        #expect(chapters.current(at: 12)?.number == 1)
        #expect(chapters.current(at: 25)?.number == 2)
    }

    @Test("There is no current chapter before the first one, or without chapters")
    func currentIsNilBeforeTheFirst() {
        #expect(items([(5, 10)]).current(at: 2) == nil)
        #expect(items([]).current(at: 2) == nil)
    }
}
