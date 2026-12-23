import LibraryModels
import Testing
import Foundation
@testable import Isora

@MainActor
struct CarPlayLibraryTests {
    @Test("Continue tab keeps started, unfinished books, most recent first")
    func continueBooks() {
        let fresh = AudiobookModel(title: "Fresh", author: "A")
        let old = AudiobookModel(title: "Old", author: "A", currentPosition: 10, lastPlayed: Date(timeIntervalSince1970: 1))
        let recent = AudiobookModel(title: "Recent", author: "A", currentPosition: 10, lastPlayed: Date(timeIntervalSince1970: 2))
        let done = AudiobookModel(title: "Done", author: "A", currentPosition: 10, isFinished: true, lastPlayed: Date())

        let books = CarPlayLibrary.continueBooks([fresh, old, done, recent])
        #expect(books.map(\.title) == ["Recent", "Old"])
    }

    @Test("Library tab sorts by title, numerically aware")
    func libraryBooks() {
        let books = CarPlayLibrary.libraryBooks([
            AudiobookModel(title: "Book 10", author: "A"),
            AudiobookModel(title: "book 2", author: "A"),
            AudiobookModel(title: "Abc", author: "A")
        ])
        #expect(books.map(\.title) == ["Abc", "book 2", "Book 10"])
    }

    @Test("A car that takes fewer rows than there are chapters gets those around the current one")
    func chapterWindow() {
        let window = CarPlayNowPlaying.window
        #expect(window(10, 3, 12) == 0..<10)
        #expect(window(100, 0, 12) == 0..<12)
        #expect(window(100, 50, 12) == 47..<59)
        #expect(window(100, 99, 12) == 88..<100)
        #expect(window(0, 0, 12) == 0..<0)
    }
}
