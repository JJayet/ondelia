import Foundation
@testable import Isora
import Testing

@Suite("The names of a story, written the same in its transcript")
struct StoryNamesTests {
    private func fixes(_ sentences: String..., people: [String] = [], notes: [String] = []) -> [NameFix] {
        StoryNames(people: people, notes: notes).misheard(in: sentences)
    }

    @Test("A name heard in another spelling takes the one of the characters")
    func misheard() {
        #expect(fixes("And Hecla.", people: ["Hekla"]) == [NameFix(heard: "Hecla", written: "Hekla")])
        #expect(fixes("“Hecla’s car,” said Sofie.", people: ["Hekla", "Sophie Lind"]) == [NameFix(heard: "Sofie", written: "Sophie")])
        #expect(fixes("Then Thorfin left.", notes: ["Thorfinn"]).first?.written == "Thorfinn")
        #expect([NameFix(heard: "Hecla", written: "Hekla")].applied(to: "And Hecla’s car.") == "And Hekla’s car.")
    }

    @Test("Another name, an everyday word and the first word of a sentence stay as they are")
    func leavesAlone() {
        #expect(fixes("Then Martine waved at Marta.", people: ["Martin"]).isEmpty)
        #expect(fixes("He made his mark on it.", "Mark it down.", people: ["Marc"]).isEmpty)
        #expect(fixes("Then Erik met Eric.", people: ["Erik", "Eric"]).isEmpty)
        #expect(fixes("And Hecla.").isEmpty)
    }

    @Test("The characters win over the notes; two spellings in the notes alone settle nothing")
    func whoIsRight() {
        #expect(fixes("And Hecla.", people: ["Hekla"], notes: ["Hecla", "Hecla"]).first?.written == "Hekla")
        #expect(fixes("And Hecla.", people: ["Hecla"], notes: ["Hekla"]).isEmpty)
        #expect(fixes("And Hecla.", notes: ["Hekla", "Hecla"]).isEmpty)
    }
}
