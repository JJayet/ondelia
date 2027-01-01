import LibraryModels
import Testing
@testable import Isora

@MainActor
@Suite("The text of a chapter", .serialized, .tags(.manager))
struct ChapterTranscriptTests {
    @Test("With nothing open to write down, it says why there is no text")
    func missing() {
        GlobalAudioManager.shared.unload()
        let transcript = ChapterTranscript(of: AudiobookModel(title: "Title", author: "Author"))
        #expect(transcript.problem == nil)

        transcript.updateRequest()

        #expect(transcript.isMissing)
        #expect(transcript.problem?.isEmpty == false)
    }
}
