import LibraryModels
import Testing
@testable import Isora

@MainActor
struct SearchFilterTests {
    @Test("A book finished at position 0 is completed, not not-started")
    func finishedAtZeroIsNotNotStarted() {
        let book = AudiobookModel(title: "Remote finish", duration: 3600, currentPosition: 0, isFinished: true)

        #expect(!SearchFilter.notStarted.includes(book))
        #expect(SearchFilter.completed.includes(book))
    }

    @Test("A fresh book is not started")
    func freshBookIsNotStarted() {
        let book = AudiobookModel(title: "Fresh", duration: 3600)

        #expect(SearchFilter.notStarted.includes(book))
        #expect(!SearchFilter.inProgress.includes(book))
    }
}
