@testable import Isora
import SwiftUI
import Testing

@MainActor
@Suite("Library: covers to a row")
struct LibraryDensityTests {
    @Test("Below the accessibility sizes, the density chosen is the one shown", arguments: [2, 3, 4])
    func keepsTheChoice(density: Int) {
        #expect(LibraryView.gridColumns(for: density, at: .xSmall) == density)
        #expect(LibraryView.gridColumns(for: density, at: .large) == density)
        #expect(LibraryView.gridColumns(for: density, at: .xxxLarge) == density)
    }

    @Test("At the accessibility sizes there are two, then one, whatever the density", arguments: [2, 3, 4])
    func widensForLargeText(density: Int) {
        #expect(LibraryView.gridColumns(for: density, at: .accessibility1) == 2)
        #expect(LibraryView.gridColumns(for: density, at: .accessibility2) == 2)
        #expect(LibraryView.gridColumns(for: density, at: .accessibility3) == 1)
        #expect(LibraryView.gridColumns(for: density, at: .accessibility5) == 1)
    }
}
