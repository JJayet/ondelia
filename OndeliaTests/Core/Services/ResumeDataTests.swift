import Foundation
import Testing
@testable import Isora

@Suite("Broken off downloads", .serialized)
@MainActor
struct ResumeDataTests {
    @Test("What a failed download leaves behind is good for one try")
    func resumeData() {
        let id = "li_\(UUID().uuidString)"
        #expect(AudiobookShelfService.takeResumeData(for: id, isWiFiOnly: false) == nil)
        AudiobookShelfService.keepResumeData(Data("half".utf8), for: id, isWiFiOnly: false)
        #expect(AudiobookShelfService.takeResumeData(for: id, isWiFiOnly: false) == Data("half".utf8))
        #expect(AudiobookShelfService.takeResumeData(for: id, isWiFiOnly: false) == nil)
    }

    @Test("A download begun on mobile data does not go on there once Wi-Fi only is asked for")
    func networkChanged() {
        let id = "li_\(UUID().uuidString)"
        AudiobookShelfService.keepResumeData(Data("half".utf8), for: id, isWiFiOnly: false)
        #expect(AudiobookShelfService.takeResumeData(for: id, isWiFiOnly: true) == nil)
        // Not left behind either.
        #expect(AudiobookShelfService.takeResumeData(for: id, isWiFiOnly: false) == nil)
    }
}
