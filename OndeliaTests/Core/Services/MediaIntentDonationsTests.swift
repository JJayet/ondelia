import Intents
import LibraryModels
import Testing
@testable import Isora

/// What iOS is given to suggest an audiobook, and what comes back when it is tapped.
@MainActor
@Suite("Media suggestions")
struct MediaIntentDonationsTests {
    @Test("An audiobook is donated as a container and nothing else, and is found again from it")
    func containerAlone() {
        let audiobook = AudiobookModel(title: "Dune", author: "Frank Herbert", duration: 3_600)
        let intent = MediaIntentDonations.intent(toPlay: audiobook)
        #expect(intent.mediaContainer?.identifier == audiobook.id.uuidString)
        #expect(intent.mediaContainer?.title == "Dune")
        #expect(intent.mediaContainer?.type == .audioBook)
        #expect(intent.mediaItems == nil && intent.mediaSearch == nil && intent.resumePlayback == nil)
        #expect(MediaIntentHandler.carried(by: intent)?.identifier == audiobook.id.uuidString)
    }

    @Test("The app says that it plays audiobooks")
    func category() {
        let categories = Bundle.main.object(forInfoDictionaryKey: "INSupportedMediaCategories") as? [String]
        #expect(categories == ["INMediaCategoryAudiobooks"])
    }
}
