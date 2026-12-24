//
//  AudiobookShelfBrowseTests.swift
//  IsoraTests
//

import AudiobookShelfClient
import Testing
import Foundation
@testable import Isora

@Suite("AudiobookShelf browsing")
struct AudiobookShelfBrowseTests {
    struct Row: Identifiable { let id: Int }

    @Test("The pager asks for the next page only from the last row, and stops at the total")
    @MainActor func pager() async {
        var asked: [Int] = []
        let pager = AudiobookShelfPager<Row> { page in
            asked.append(page)
            return ((page * 2..<page * 2 + 2).map(Row.init), 3)
        }
        await pager.loadMore()
        await pager.loadMore(after: Row(id: 0))  // not the last row: ignored
        await pager.loadMore(after: Row(id: 1))
        await pager.loadMore(after: Row(id: 3))  // total reached: ignored
        #expect(asked == [0, 1])
        #expect(pager.items.map(\.id) == [0, 1, 2, 3])
        #expect(pager.isExhausted)
    }
}

@Suite("AudiobookShelf server collections")
struct AudiobookShelfCollectionTests {
    @Test("A collection and a series with the same id stand for different Collections")
    func collectionIDs() {
        let series = AudiobookShelfAPI.Series(id: "x", name: "S")
        let collection = AudiobookShelfAPI.Series(id: "x", name: "C", isCollection: true)
        #expect(AudiobookShelfCatalog.collectionID(for: series) == AudiobookShelfCatalog.collectionID(forSeries: "x"))
        #expect(AudiobookShelfCatalog.collectionID(for: collection) != AudiobookShelfCatalog.collectionID(for: series))
        #expect(collection.hiddenKind == .collection)
    }
}
