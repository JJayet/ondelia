@testable import Isora
import Testing

@Suite("The Librarian: what is dictated")
@MainActor
struct DictationTests {
    @Test("What is heard takes the place of what was heard before, as the words settle")
    func settles() {
        #expect(Dictation.draft("", with: "I am", after: "") == "I am")
        #expect(Dictation.draft("I am", with: "I’m tired", after: "I am") == "I’m tired")
    }

    @Test("What the listener types while they dictate stays")
    func typed() {
        #expect(Dictation.draft("Hello.", with: "I am", after: "") == "Hello. I am")
        #expect(Dictation.draft("I am, really", with: "I am tired", after: "I am") == "I am tired, really")
    }

    @Test("Once the listener changes the words heard, only the following ones are added")
    func corrected() {
        #expect(Dictation.draft("I was", with: "I am tired", after: "I am") == "I was tired")
        #expect(Dictation.draft("I was", with: "Island", after: "I am") == "I was")
    }
}
