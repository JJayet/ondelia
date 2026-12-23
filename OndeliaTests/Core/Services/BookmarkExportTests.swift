import Foundation
import LibraryModels
import Testing
@testable import Isora

@Suite("Sharing bookmarks", .serialized)
@MainActor
struct BookmarkExportTests {
    @Test("Bookmarks are listed in order, with their notes, under the audiobook")
    func list() {
        let store = SwiftDataController.inMemory()
        let book = AudiobookModel(title: "Dune", author: "Frank Herbert")
        store.context.insert(book)
        for (title, note, time) in [("Late", "The box", 3_723.0), (BookmarkModel.defaultTitle(at: 65), nil, 65)] {
            let bookmark = BookmarkModel(title: title, note: note, timestamp: time)
            store.context.insert(bookmark)
            bookmark.audiobook = book
        }
        #expect(BookmarkExport.text(for: book) == "Dune – Frank Herbert\n\n1:05\n\n1:02:03  Late\nThe box")
    }
}
