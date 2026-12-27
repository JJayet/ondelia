import Testing
@testable import Isora

@MainActor
struct AppOpeningTests {
    @Test func theLibraryIsThereWithinAFifthOfASecond() {
        // Asked for later than the first second, a cell has no place: the last there can be is the one that counts.
        #expect((0..<200).allSatisfy { _ in AppOpening.nextCell() <= AppOpening.lastCell })
        #expect(AppOpening.delay(of: AppOpening.lastCell) > 0)
        #expect(AppOpening.delay(of: AppOpening.lastCell) + AppOpening.duration <= 0.2)
    }
}
