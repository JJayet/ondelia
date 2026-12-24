import Testing
@testable import Isora

@Suite("What's New")
struct WhatsNewTests {
    @Test("Shown once after an update, never to a new listener")
    func shownOnce() {
        #expect(WhatsNew.shouldShow(seen: nil, isNewListener: false))
        #expect(WhatsNew.shouldShow(seen: "1.51", isNewListener: false))
        #expect(!WhatsNew.shouldShow(seen: WhatsNew.version, isNewListener: false))
        #expect(!WhatsNew.shouldShow(seen: nil, isNewListener: true))
    }
}
