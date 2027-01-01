import Foundation
@testable import Isora
import LibraryModels
import Testing

/// The page of the story so far: told from the start, its people, and the questions about it.
extension ChapterNotesTests {
    /// How often it was asked for each thing.
    private final class Asked: @unchecked Sendable { var parts = 0, casts = 0, questions: [String] = [], said: [String] = [] }

    private func answering(_ asked: Asked, answer: String = "He dives. [2]") {
        let answers: @Sendable (String) -> String = { request in
            if request.contains("title of two to five words") {
                asked.parts += 1
                return "Under the Sea\n\(Self.told(1)) \(Self.told(3))"
            }
            if request.contains("Who is in this story?") {
                asked.casts += 1
                return "Ned Lande | a harpooner | wants to leave\nA sailor | a man | sleeps\nNobody | a ghost | is in no note"
            }
            if request.contains("Follow the plotlines") { return "none" }
            asked.questions.append(request)
            return answer
        }
        notes.mind = { Scribe(answers: answers) }
    }

    @Test("The story from its start has a title for each part, ends where the listener is, and keeps what it wrote")
    func story() async throws {
        let asked = Asked()
        answering(asked)
        try await prepared()
        audiobook.currentPosition = 2_700
        let story = try await notes.story(of: audiobook)
        #expect(story.sentences == [Self.told(1), Self.told(3), Self.told(5)])
        #expect(story.chapters == [1, 3, 5])
        #expect(story.headings[0] == "Under the Sea")
        #expect(story.headings[2]?.contains("5") == true)
        #expect(notes.told(.full, of: audiobook) == story)
        let count = asked.parts
        _ = try await notes.story(of: audiobook)
        #expect(asked.parts == count)
        // Gone back, it would tell what comes next.
        audiobook.currentPosition = 1_300
        #expect(notes.told(.full, of: audiobook) == nil)
        // The part goes on with the next chapter: what it was before is not kept beside it.
        audiobook.currentPosition = 3_000
        try await prepared()
        _ = try await notes.story(of: audiobook)
        struct Part: Decodable { let notes: [String] }
        #expect(notes.kept(.story, of: audiobook.id, as: [Part].self)?.map(\.notes.count) == [5])
    }

    @Test("The people the notes name, once found; a name put right is right there too")
    func people() async throws {
        let asked = Asked()
        answering(asked)
        try await prepared()
        try await notes.meetPeople(of: audiobook)
        let person = try #require(notes.people[audiobook.id]?.first)
        #expect(notes.people[audiobook.id]?.count == 1)
        #expect(person == RecapPerson(name: "Ned Lande", role: "A harpooner", about: "Wants to leave.", lastChapter: 4))
        notes.fix("Ned Lande", as: "Ned Land", in: audiobook.id)
        #expect(notes.people[audiobook.id]?.first?.name == "Ned Land")
        let count = asked.casts
        try await notes.meetPeople(of: audiobook)
        #expect(asked.casts == count)
        #expect(notes.people[audiobook.id]?.first?.name == "Ned Land")
    }

    @Test("A question is answered from the chapters heard; one said in distress reaches no model")
    func questions() async throws {
        let asked = Asked()
        answering(asked)
        try await prepared()
        let questions = RecapQuestions(about: audiobook, notes: notes, announce: { asked.said.append($0) })
        questions.ask("  Who dives?  ")
        questions.ask("And then?")
        for _ in 0..<500 where questions.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        #expect(questions.turns.map(\.question) == ["Who dives?"])
        #expect(questions.turns.last?.state == .answered(RecapAnswer("He dives. [2]", heard: [2])))
        #expect(asked.questions.first?.contains(Self.told(4)) == true)
        questions.ask("je veux mourir")
        #expect(questions.turns.last?.state == .answered(RecapAnswer(Distress.answer(), heard: [])))
        #expect(asked.questions.count == 1)
        // VoiceOver says each answer once it is whole, as it is shown.
        #expect(asked.said == [RecapAnswer("He dives. [2]", heard: [2]).text, Distress.answer()])
        // Nor does any see it with the next one.
        questions.ask("And after that?")
        for _ in 0..<500 where questions.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        #expect(asked.questions.count == 2)
        #expect(asked.questions.last?.contains("Who dives?") == true)
        #expect(asked.questions.last?.contains("mourir") == false)
        #expect(asked.questions.last?.contains(Distress.answer()) == false)
    }

    @Test("Summaries turned off while a question waits, nothing is sent", arguments: [true, false])
    func questionTurnedOff(isStopped: Bool) async throws {
        let asked = Asked()
        answering(asked)
        try await prepared()
        let questions = RecapQuestions(about: audiobook, notes: notes)
        questions.ask("Who dives?")
        #expect(notes.asking[audiobook.id] != nil)
        // From this device, which stops what is under way; or from another one, which only says so.
        if isStopped { notes.stop() } else { notes.isOn = { false } }
        for _ in 0..<500 where questions.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        #expect(asked.questions.isEmpty)
        #expect(questions.turns.last?.state == .failed(isStopped ? .unwritable : .unavailable))
        #expect(notes.asking.isEmpty)
    }

    /// Answers a question once it is let through.
    private struct Slow: RecapMind {
        let writer = ChapterNoteModel.Writer.device
        let version = 1
        let room = 9_000
        let gates: [String: Gate]
        var reply = "He dives. [2]"

        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String { "" }
        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String { "" }
        func answer(_ request: String, soFar: SoFar?) async throws -> String {
            for (question, gate) in gates where request.contains(question) { await gate.pass() }
            return reply
        }
    }

    @Test(
        "Summaries turned off while an answer is on its way, it is not shown",
        arguments: [true, false], ["He dives. [2]", "It was not told. [0]"]
    )
    func answerTurnedOff(isStopped: Bool, reply: String) async throws {
        try await prepared()
        let gate = Gate()
        notes.mind = { Slow(gates: ["Who dives?": gate], reply: reply) }
        let questions = RecapQuestions(about: audiobook, notes: notes)
        questions.ask("Who dives?")
        try await gate.reached()
        if isStopped { notes.stop() } else { notes.isOn = { false } }
        gate.open()
        for _ in 0..<500 where questions.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        #expect(questions.turns.last?.state == .failed(isStopped ? .unwritable : .unavailable))
    }

    @Test("The page closed and opened again, a question of before does not hide the one asked since from being stopped")
    func questionOfBefore() async throws {
        try await prepared()
        let (first, second) = (Gate(), Gate())
        notes.mind = { Slow(gates: ["Who dives?": first, "Who sails?": second]) }
        let (before, since) = (RecapQuestions(about: audiobook, notes: notes), RecapQuestions(about: audiobook, notes: notes))
        before.ask("Who dives?")
        try await first.reached()
        before.stop()
        since.ask("Who sails?")
        try await second.reached()
        first.open()
        for _ in 0..<500 where before.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        notes.stop()
        second.open()
        for _ in 0..<500 where since.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        #expect(since.turns.last?.state == .failed(.unwritable))
        #expect(notes.asking.isEmpty)
    }

    @Test("A question is answered from what was said too, with the names right and nothing past the listener")
    func questionFromTheText() async throws {
        let asked = Asked()
        answering(asked)
        try await prepared()
        say("Then Ned Landde hid the key.", at: 300)
        say("Half of this was heard.", at: 2_400)
        say("The other secret comes next.", at: 2_700)
        // Two words into the last stretch.
        audiobook.currentPosition = 2_702
        let questions = RecapQuestions(about: audiobook, notes: notes)
        questions.ask("Where is the key?")
        for _ in 0..<500 where questions.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        let request = try #require(asked.questions.first)
        #expect(request.contains("[1] Then Ned Lande hid the key."))
        #expect(request.contains("[5] Half of this was heard."))
        #expect(request.contains("The other"))
        #expect(!request.contains("secret"))
    }

    @Test("An answer says where it was heard, in a chapter with a note or in the one under way", arguments: [1, 5])
    func answersWithTheirPassage(chapter: Int) async throws {
        let asked = Asked()
        answering(asked, answer: "The silver key is under the stove. [\(chapter)]")
        try await prepared()
        say("Ned Lande sleeps in the kitchen.", at: 0)
        say("He hides the silver key under the stove.", at: 300)
        say("The silver key under the stove is gone.", at: 2_400)
        audiobook.currentPosition = 2_700
        let questions = RecapQuestions(about: audiobook, notes: notes)
        questions.ask("Where did he put it?")
        for _ in 0..<500 where questions.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        guard case .answered(let answer) = questions.turns.last?.state else { return try #require(Bool(false)) }
        #expect(answer.chapter == chapter)
        #expect(answer.isNoted == (chapter == 1))
        #expect(answer.start == (chapter == 1 ? 300 : 2_400))
        // Gone back, there is nothing there to hear yet.
        audiobook.currentPosition = 2_400
        #expect(await notes.place(of: answer.text, in: 5, of: audiobook) == nil)
    }

    @Test("A failure leaves what another writer left: its words, or that it tried")
    func failuresOfTwoWriters() throws {
        let chapter = try #require(ChapterNotes.heard(in: audiobook).first)
        func texts() -> [String] { notes.notes(for: audiobook.id).map(\.text).sorted() }
        notes.keep("", of: chapter, in: audiobook.id, by: Scribe())
        notes.keep("", of: chapter, in: audiobook.id, by: Scribe(writer: .chatGPT))
        notes.keep("", of: chapter, in: audiobook.id, by: Scribe())
        #expect(texts() == ["", ""])
        notes.keep("Nemo dives.", of: chapter, in: audiobook.id, by: Scribe())
        #expect(texts() == ["Nemo dives."])
        notes.keep("", of: chapter, in: audiobook.id, by: Scribe(writer: .chatGPT))
        #expect(texts() == ["", "Nemo dives."])
        #expect(notes.unwritten(in: audiobook).contains(chapter) == false)
    }

    @Test("Cut short out of sight, what the listener asked for goes on from where it was once the app is back", arguments: [false, true])
    func resumes(isBackAtOnce: Bool) async throws {
        var isAway = true
        var heard: [TimeInterval] = []
        notes.isInBackground = { isAway }
        notes.openEar = { _, _ in
            { range in
                if isAway, range.lowerBound == 1_200 {
                    // Back before the failure is looked at.
                    if isBackAtOnce { Task { isAway = false } }
                    throw RecapFailure.unheard
                }
                heard.append(range.lowerBound)
                return Array(repeating: "word", count: 60).joined(separator: " ")
            }
        }
        notes.prepare(audiobook)
        for _ in 0..<500 where notes.notes(for: audiobook.id).isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        if !isBackAtOnce { #expect(notes.isPreparing(audiobook.id)) }
        isAway = false
        for _ in 0..<500 where notes.isWriting(about: audiobook.id) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(heard.count { $0 == 1_800 } == 1)
        #expect(Set(heard) == [1_800, 1_200, 600, 0])
        #expect(notes.unwritten(in: audiobook).isEmpty)
        #expect(notes.problem == nil)
    }
}
