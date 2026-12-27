import AVFoundation
@testable import Isora
import Testing

@Suite("The voice of the recap")
struct RecapVoicesTests {
    @Test("The best quality on the device, in the language of the recap", arguments: ["fr", "en"])
    func best(language: String) async throws {
        let voice = try #require(await RecapVoices.bestNow(for: language))
        #expect(voice.language.hasPrefix(language))
        let others = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix(language + "-") && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        #expect(others.allSatisfy { $0.quality.rawValue <= voice.quality.rawValue })
        #expect(RecapVoices.best(for: language) == voice)
    }
}
