import Foundation
@testable import Isora
import Testing

@Suite("What a recap is about")
struct RecapPlanTests {
    /// Ten chapters of 20 minutes, after a minute of opening credits and before two of closing ones.
    private let chapters: [RecapChapter] = {
        var chapters = [RecapChapter(number: 1, title: "Opening Credits", range: 0..<60)]
        for index in 0..<10 {
            let start = 60 + Double(index) * 1_200
            chapters.append(RecapChapter(number: index + 2, title: "Chapter \(index + 1)", range: start..<(start + 1_200)))
        }
        chapters.append(RecapChapter(number: 12, title: "Closing Credits", range: 12_060..<12_300))
        return chapters
    }()

    private func note(_ index: Int, _ text: String, version: Int = 1, at date: Date = .distantPast) -> ChapterNote {
        ChapterNote(range: chapters[index].range, text: text, writer: "device", version: version, writtenAt: date)
    }

    @Test("Only the chapters behind the listener, credits left out")
    func heard() {
        #expect(RecapPlan.heard(chapters, upTo: 2_460).map(\.number) == [2, 3])
        #expect(RecapPlan.heard(chapters, upTo: 2_459).map(\.number) == [2, 3])
        #expect(RecapPlan.heard(chapters, upTo: 2_400).map(\.number) == [2])
        #expect(RecapPlan.heard(chapters, upTo: .infinity).map(\.number) == Array(2...11))
    }

    @Test("A long chapter called like credits is a chapter")
    func longIntro() {
        let intro = RecapChapter(number: 1, title: "Intro", range: 0..<1_500)
        #expect(RecapPlan.heard([intro], upTo: 1_600) == [intro])
    }

    @Test("The chapter under way counts up to the listener, once there is something to tell")
    func stretch() throws {
        #expect(RecapPlan.stretch(of: chapters, upTo: 1_300) == nil)
        let stretch = try #require(RecapPlan.stretch(of: chapters, upTo: 1_860))
        #expect(stretch.number == 3)
        #expect(stretch.range == 1_260..<1_860)
        let long = RecapChapter(number: 1, title: "All of it", range: 0..<36_000)
        #expect(RecapPlan.stretch(of: [long], upTo: 10_000)?.range == 9_000..<10_000)
    }

    @Test("Two devices' notes on one chapter: the last with words in it")
    func twins() {
        let chapter = chapters[1]
        let old = note(1, "Old", at: Date(timeIntervalSince1970: 1))
        let new = note(1, "New", at: Date(timeIntervalSince1970: 2))
        let failed = note(1, "", at: Date(timeIntervalSince1970: 3))
        #expect(RecapPlan.note(on: chapter, in: [failed, old, new])?.text == "New")
        #expect(RecapPlan.note(on: chapter, in: [failed])?.isFailed == true)
        #expect(RecapPlan.note(on: chapters[2], in: [failed, old, new]) == nil)
    }

    @Test("A chapter that failed waits for another writer")
    func unwritten() {
        let heard = RecapPlan.heard(chapters, upTo: 3_660)
        let notes = [note(1, "Said"), note(2, "")]
        #expect(RecapPlan.unwritten(heard, in: notes, writer: "device", version: 1).map(\.number) == [4])
        #expect(RecapPlan.unwritten(heard, in: notes, writer: "chatGPT", version: 1).map(\.number) == [3, 4])
        #expect(RecapPlan.unwritten(heard, in: notes, writer: "device", version: 2).map(\.number) == [3, 4])
    }

    @Test("Two devices that write differently each try a chapter once, not in turn for ever")
    func unwrittenByTwo() {
        let heard = [chapters[1]]
        let device = ChapterNote(range: chapters[1].range, text: "", writer: "device", version: 2)
        let chatGPT = ChapterNote(range: chapters[1].range, text: "", writer: "chatGPT", version: 1)
        #expect(RecapPlan.unwritten(heard, in: [device], writer: "device", version: 1).isEmpty)
        #expect(RecapPlan.unwritten(heard, in: [device], writer: "chatGPT", version: 1) == heard)
        #expect(RecapPlan.unwritten(heard, in: [device, chatGPT], writer: "device", version: 2).isEmpty)
        #expect(RecapPlan.unwritten(heard, in: [device, chatGPT], writer: "chatGPT", version: 1).isEmpty)
        #expect(RecapPlan.unwritten(heard, in: [device, chatGPT], writer: "device", version: 3) == heard)
    }

    @Test("A recap goes back six chapters, and leaves out those that failed")
    func told() {
        let heard = RecapPlan.heard(chapters, upTo: .infinity)
        let notes = (1...10).map { note($0, $0 == 8 ? "" : "\($0)") }
        #expect(RecapPlan.told(heard, in: notes).map(\.text) == ["5", "6", "7", "9", "10"])
    }

    @Test("A part of the story that is full stays as it is; the last one grows")
    func parts() {
        let notes = (1...10).map { note($0, $0 == 8 ? "" : "\($0)") }
        let heard = RecapPlan.heard(chapters, upTo: .infinity)
        let parts = RecapPlan.parts(heard, of: 12, in: notes).map { $0.map(\.text) }
        #expect(parts == [["1", "2", "3", "4", "5"], ["6", "7", "9", "10"]])
        #expect(RecapPlan.parts(Array(heard.dropLast(3)), of: 12, in: notes).map { $0.map(\.text) } == [parts[0], ["6", "7"]])
        // A long audiobook has six of them, not twenty.
        let long = (1...100).map { RecapChapter(number: $0, title: "", range: Double($0) * 600..<Double($0 + 1) * 600) }
        #expect(RecapPlan.parts(long, of: 100, in: long.map { ChapterNote(range: $0.range, text: "x") }).count == 6)
    }

    @Test("Offered after enough days, never when turned off or never played")
    func due() {
        let now = Date()
        let week = now.addingTimeInterval(-7 * 24 * 3600)
        #expect(RecapPlan.isDue(lastPlayed: week, days: 7, now: now))
        #expect(!RecapPlan.isDue(lastPlayed: week.addingTimeInterval(60), days: 7, now: now))
        #expect(!RecapPlan.isDue(lastPlayed: week, days: 0, now: now))
        #expect(!RecapPlan.isDue(lastPlayed: .distantPast, days: 3, now: now))
    }
}

@Suite("The words of a recap")
struct RecapTextTests {
    @Test("Pieces end with a sentence and fit; a text without full stops is cut")
    func pieces() {
        let sentence = "Nemo takes the helm."
        let text = Array(repeating: sentence, count: 10).joined(separator: " ")
        let pieces = RecapText.pieces(of: text, limit: 50)
        #expect(pieces.count == 5)
        #expect(pieces.allSatisfy { $0.count <= 50 && $0.hasSuffix(".") })
        #expect(RecapText.pieces(of: String(repeating: "a", count: 120), limit: 50).map(\.count) == [50, 50, 20])
        #expect(RecapText.pieces(of: "", limit: 50).isEmpty)
    }

    @Test("Titles, bullets, bold and quotes go")
    func tidy() {
        #expect(RecapText.tidy("Here is the summary:\n\n- Nemo dives.\n- Ned **plots**.") == "Nemo dives. Ned plots.")
        #expect(RecapText.tidy("“Nemo dives.”") == "Nemo dives.")
        #expect(RecapText.tidy("« Oui », dit Ned. « Non »") == "« Oui », dit Ned. « Non »")
        #expect(RecapText.tidy("1. Nemo dives.\n2. Ned plots.") == "Nemo dives. Ned plots.")
    }

    @Test("About half a minute is read, however much was written")
    func spoken() {
        let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "Easter", "Christmas"]
        let sentences = days.map { "Aronnax, Conseil and Ned Land are still held aboard the Nautilus on \($0)." }
        let spoken = RecapText.spoken(sentences.joined(separator: " "))
        #expect(spoken.count == 8)
        let recap = Recap(sentences: spoken, position: 0, language: "en")
        #expect(recap.duration < 52)
        #expect(recap.timeLeft(from: 8) == 0)
        #expect(RecapText.spoken("Short one.") == ["Short one."])
        // A model that starts over is not followed.
        #expect(RecapText.spoken("Nemo dives. Ned plots. Nemo dives. Ned plots.") == ["Nemo dives.", "Ned plots."])
    }

    @Test("While it is written, the last sentence waits for its end, and those given stay")
    func spokenSoFar() {
        #expect(RecapText.spoken("Nemo", isWhole: false).isEmpty)
        #expect(RecapText.spoken("Nemo dives. Ned plo", isWhole: false) == ["Nemo dives."])
        #expect(RecapText.spoken("Nemo dove. Ned plots.", after: ["Nemo dives."]) == ["Nemo dives.", "Ned plots."])
    }

    @Test("A corrected name is corrected everywhere, and nowhere else")
    func fixes() {
        let fixes = [NameFix(heard: "Ned Lande", written: "Ned Land"), NameFix(heard: "Conseil", written: "Council $1")]
        #expect(fixes.applied(to: "Ned Lande dives. ned lande, too.") == "Ned Land dives. Ned Land, too.")
        #expect(fixes.applied(to: "Ned Landers dives.") == "Ned Landers dives.")
        #expect(fixes.applied(to: "Conseil waits.") == "Council $1 waits.")
    }

    @Test("A name that is an everyday word too leaves the word alone, and can be put back")
    func everydayNames() {
        let text = "Rose cueille une rose. ROSE rit."
        let fix = NameFix(heard: "Rose", written: "Roze")
        #expect([fix].applied(to: text) == "Roze cueille une rose. Roze rit.")
        #expect([fix, NameFix(heard: "Roze", written: "Rose")].applied(to: text) == "Rose cueille une rose. Rose rit.")
    }

    @Test("Names are found inside sentences, after an apostrophe too")
    func names() async {
        #expect(RecapNames.capitalized(in: "Le matin, Ned Lande suit l’Aronnax jusqu’au Nautilus.") == ["Ned Lande", "Aronnax", "Nautilus"])
        #expect(RecapNames.capitalized(in: "Personne ne parle.").isEmpty)
        let names = await RecapNames.names(in: ["Then Nemo meets Ned Lande.", "There Nemo dives."])
        #expect(names.first?.contains("Nemo") == true)
    }

    @Test("The title is the first line, when it is one")
    func titled() {
        #expect(RecapText.titled("**Under the Sea**\nNemo dives.").title == "Under the Sea")
        #expect(RecapText.titled("Nemo dives.\nNed plots.").title == nil)
        #expect(RecapText.titled("Nemo dives.").text == "Nemo dives.")
        #expect(RecapText.titled("Under the S", isWhole: false).text.isEmpty)
    }

    @Test("Each sentence comes from the chapter it shares words with, never from before the one it follows")
    func chapters() {
        let notes = [
            (number: 2, text: "Nemo saves a pearl diver from a shark."), (number: 3, text: "The Nautilus crosses the Arabian Tunnel."),
            (number: 5, text: "Ned harpoons a dugong near the shore.")
        ]
        #expect(RecapText.chapters(of: ["A shark attacks a diver.", "They cross the Arabian Tunnel.", "Then a dugong."], in: notes) == [2, 3, 5])
        #expect(RecapText.chapters(of: ["Ned harpoons a dugong.", "Nothing in common."], in: notes) == [5, 5])
        #expect(RecapText.chapters(of: ["Anything."], in: []).isEmpty)
    }

    @Test("The people named, once each, in what a model wrote")
    func people() {
        let notes = [(number: 1, text: "Le professeur Aronnax embarque avec Ned Land."), (number: 4, text: "Ned plonge. Le second salue.")]
        let text = """
            - **Ned Land** | harponneur canadien | veut s'enfuir
            Ned | marin | le même
            Professeur Aronnax | naturaliste | raconte.
            Le second du Nautilus | officier | salue
            Un matelot | marin | dort
            Jules Verne | auteur | n'est dans aucune note
            """
        let people = RecapPerson.people(in: text, from: notes)
        #expect(people.map(\.name) == ["Ned Land", "Professeur Aronnax"])
        #expect(people.map(\.properName) == ["Ned Land", "Aronnax"])
        #expect(people.first?.role == "Harponneur canadien")
        #expect(people.first?.about == "Veut s'enfuir.")
        #expect(RecapPerson(name: "Le second du Nautilus", role: "", about: "").properName == nil)
        #expect(RecapPerson.people(in: text, from: notes, isWhole: false).count == 2)
    }

    @Test("An answer points only at a chapter the listener heard")
    func answers() {
        #expect(RecapAnswer("Ned is a harpooner. [2]", heard: [1, 2]) == RecapAnswer("Ned is a harpooner.[2]", heard: [2]))
        #expect(RecapAnswer("Ned is a harpooner. [2]", heard: [1, 2]).chapter == 2)
        #expect(RecapAnswer("The book has not told it yet. [0]", heard: [1, 2]).chapter == nil)
        #expect(RecapAnswer("He leaves. [30]", heard: [1, 2]).chapter == nil)
        #expect(RecapAnswer("He leaves. [3", heard: [3], isWhole: false).text == "He leaves.")
        // The chapter under way: it can be the source, and has no note to see.
        let underWay = RecapAnswer("He leaves. [3]", heard: [1, 2, 3], noted: [1, 2])
        #expect(underWay.chapter == 3 && !underWay.isNoted)
        #expect(RecapAnswer("He leaves. [2]", heard: [1, 2, 3], noted: [1, 2]).isNoted)
    }
}
