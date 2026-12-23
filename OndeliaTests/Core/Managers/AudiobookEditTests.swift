import Foundation
import LibraryModels
import Testing
import UIKit
@testable import Isora

@MainActor
@Suite("Editing an audiobook")
struct AudiobookEditTests {
    private let manager = AudiobookManager(swiftDataController: .inMemory())

    private func book() -> AudiobookModel {
        let book = AudiobookModel(title: "Dune", author: "Frank Herbert", narrator: "Scott Brick", duration: 100)
        manager.swiftDataController.context.insert(book)
        manager.refreshAudiobooks()
        return book
    }

    @Test("Trimmed; an emptied author or narrator goes, an emptied title does not")
    func details() {
        let book = book()
        manager.update(book, title: "  ", author: " Herbert ", narrator: "")
        #expect(book.title == "Dune")
        #expect(book.author == "Herbert")
        #expect(book.narrator == nil)
    }

    @Test("A new cover is drawn at once in place of the cached one, and can be removed")
    func cover() throws {
        let book = book()
        func jpeg(_ color: UIColor) throws -> Data {
            let size = CGSize(width: 8, height: 8)
            return try #require(UIGraphicsImageRenderer(size: size).image {
                color.setFill()
                $0.fill(CGRect(origin: .zero, size: size))
            }.coverJPEGData())
        }
        manager.update(book, title: "Dune", author: "", narrator: "", cover: .replace(try jpeg(.red)))
        let first = try #require(CoverImageCache.image(for: book))

        manager.update(book, title: "Dune", author: "", narrator: "", cover: .replace(try jpeg(.blue)))
        #expect(CoverImageCache.image(for: book) !== first)

        manager.update(book, title: "Dune", author: "", narrator: "", cover: .remove)
        #expect(CoverImageCache.image(for: book) == nil)
    }
}
