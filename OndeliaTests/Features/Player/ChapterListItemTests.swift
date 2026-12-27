import Foundation
import LibraryModels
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

    @MainActor
    @Test("Out of the player, an audiobook never started, or finished, has no chapter being heard")
    func noCurrentChapterUnlessListening() {
        #expect(!AudiobookModel(duration: 100, currentPosition: 0).hasCurrentChapter)
        #expect(AudiobookModel(duration: 100, currentPosition: 40).hasCurrentChapter)
        #expect(!AudiobookModel(duration: 100, currentPosition: 100, isFinished: true).hasCurrentChapter)
    }

    @Test("An English placeholder stored by an old import reads as no title, a real one stays")
    func placeholderTitles() {
        let numbered = ChapterModel.displayTitle(nil, number: 3)

        #expect(ChapterModel(title: "Chapter 3", chapterNumber: 3).ownTitle == nil)
        #expect(ChapterModel(title: "", chapterNumber: 3).displayTitle == numbered)
        #expect(ChapterModel(title: "Chapter 3", chapterNumber: 3).displayTitle == numbered)
        // The number in the title is the book's own, not the chapter's place in the file.
        #expect(ChapterModel(title: "Chapter 1", chapterNumber: 3).displayTitle == "Chapter 1")
        #expect(ChapterModel(title: "The Shire", chapterNumber: 3).displayTitle == "The Shire")
    }

    @Test("A chapter that is nothing but credits says which kind")
    func chapterTakesItsCredits() {
        let chapter = ChapterModel(title: "Closing Credits", chapterNumber: 7, startTime: 100, endTime: 160)
        let closing = CreditsSpan(id: UUID(), start: 100, end: 160, kind: .closing)
        let inside = CreditsSpan(id: UUID(), start: 100, end: 120, kind: .opening)

        #expect(ChapterListItem(chapter, credits: [closing]).credits == .closing)
        #expect(ChapterListItem(chapter, credits: [inside]).credits == nil)
        #expect(ChapterListItem(chapter).credits == nil)
    }
}
