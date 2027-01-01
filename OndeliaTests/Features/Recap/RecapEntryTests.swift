import Testing
import UIKit
@testable import Isora

@Suite("The player's summary menu")
@MainActor
struct RecapEntryTests {
    @Test("Each entry has a name and a symbol of its own, which iOS has", arguments: RecapEntry.allCases)
    func symbols(entry: RecapEntry) {
        #expect(UIImage(systemName: entry.symbol) != nil)
        #expect(RecapEntry.allCases.filter { $0.symbol == entry.symbol || $0.name == entry.name } == [entry])
    }
}
