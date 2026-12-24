import LibraryModels
import Testing
@testable import Isora

@MainActor
struct ListeningTimeTests {
    @Test("Time left counts from the position at the audiobook's speed, and a finished one has none")
    func timeLeft() {
        // A third of the way in, as one marked as finished by hand can be.
        let book = AudiobookModel(title: "Dune", duration: 3600, currentPosition: 1200)
        let speed = Double(GlobalAudioManager.shared.storedSpeed(for: book))
        #expect(book.timeLeft == 2400 / speed)

        book.isFinished = true
        #expect(book.timeLeft == 0)
    }
}
