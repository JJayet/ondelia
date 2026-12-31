import Foundation
@testable import Isora
import LibraryModels
import Testing

/// An audiobook without chapters, told in parts of half an hour.
extension ChapterNotesTests {
    /// Two hours and five minutes in one file, the listener ten minutes into the third part.
    private func withoutChapters(_ chapters: [ChapterModel] = []) {
        audiobook.chapters = chapters
        audiobook.duration = 7_500
        audiobook.currentPosition = 4_200
    }

    @Test("Parts are of half an hour, the last one a little longer rather than a few minutes long")
    func partsOfAnAudiobook() {
        #expect(RecapPlan.parts(of: 7_500).map(\.range) == [0..<1_800, 1_800..<3_600, 3_600..<5_400, 5_400..<7_500])
        #expect(RecapPlan.parts(of: 6_300).map(\.range.upperBound) == [1_800, 3_600, 5_400, 6_300])
        #expect(RecapPlan.parts(of: 1_200).map(\.range) == [0..<1_200])
        #expect(RecapPlan.parts(of: 7_500).allSatisfy { $0.unit == .part })
        #expect(RecapPlan.isCut(0, lasting: 1_200) && RecapPlan.isCut(1, lasting: 36_000) && RecapPlan.isCut(3, lasting: 36_000))
        #expect(!RecapPlan.isCut(1, lasting: 3_600) && !RecapPlan.isCut(12, lasting: 36_000))
    }

    @Test("Without chapters, or with one for the whole of it, there are notes and a recap all the same", arguments: [false, true])
    func recapWithoutChapters(hasOne: Bool) async throws {
        withoutChapters(hasOne ? [ChapterModel(title: "Vingt mille lieues", chapterNumber: 0, startTime: 0, endTime: 7_500)] : [])
        #expect(notes.offersRecap(of: audiobook))
        #expect(notes.unwritten(in: audiobook).map(\.number) == [1, 2])
        try await prepared()
        #expect(notes.notes(for: audiobook.id).map(\.range.upperBound).sorted() == [1_800, 3_600])
        let recap = try await notes.recap(of: audiobook)
        #expect(recap.sentences == (1...3).map { Self.told($0) })
        #expect(recap.chapters.last == 3)
        notes.mind = { Scribe(answers: { _ in "Under the Sea\n\(Self.told(1))" }) }
        #expect(try await notes.story(of: audiobook).headings.values.contains(RecapUnit.part.whereYouAre(3)))
    }

    @Test("The note on a part is written as the next one begins")
    func partEnds() async throws {
        withoutChapters()
        audiobook.currentPosition = 1_795
        notes.played(audiobook, to: 1_795)
        #expect(!notes.isWriting(about: audiobook.id))
        audiobook.currentPosition = 1_800
        notes.played(audiobook, to: 1_800)
        for _ in 0..<300 where notes.notes(for: audiobook.id).isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(notes.notes(for: audiobook.id).map(\.text) == [Self.told(1)])
        for _ in 0..<300 where notes.isWriting(about: audiobook.id) { try await Task.sleep(for: .milliseconds(10)) }
        // A jump is not listening, into the next part or further on.
        for position in [3_700.0, 7_000] {
            audiobook.currentPosition = position
            notes.played(audiobook, to: position)
            try await Task.sleep(for: .milliseconds(60))
            #expect(!notes.isWriting(about: audiobook.id))
            #expect(notes.notes(for: audiobook.id).count == 1)
        }
        // What was waited for above does come when a part is heard to its end.
        for position in [3_595.0, 3_600] {
            audiobook.currentPosition = position
            notes.played(audiobook, to: position)
        }
        try await Task.sleep(for: .milliseconds(60))
        #expect(notes.isWriting(about: audiobook.id) || notes.notes(for: audiobook.id).count == 2)
    }

    @Test("A recap kept from when the whole audiobook was one chapter is written again, in parts")
    func recapInAnotherUnit() async throws {
        withoutChapters([ChapterModel(title: "Vingt mille lieues", chapterNumber: 0, startTime: 0, endTime: 7_500)])
        try await prepared()
        let old = Recap(sentences: ["Nemo dives."], chapters: [1], position: 4_200, language: ChapterNotes.language)
        notes.keep(old, as: .recap, of: audiobook.id)
        #expect(try await notes.recap(of: audiobook).chapters.last == 3)
        // One in chapters is as good as before.
        audiobook.chapters = (0..<5).map {
            ChapterModel(title: "\($0)", chapterNumber: Int16($0), startTime: Double($0) * 1_500, endTime: Double($0 + 1) * 1_500)
        }
        notes.keep(old, as: .recap, of: audiobook.id)
        #expect(try await notes.recap(of: audiobook) == old)
    }

    @Test("A download brings chapters: what was told in parts, or is being, is written again", arguments: [false, true])
    func chaptersOfTheDownload(isUnderWay: Bool) async throws {
        withoutChapters()
        try await prepared()
        let gate = Gate()
        if !isUnderWay { gate.open() }
        notes.mind = { Scribe(gate: gate) }
        let writing = Task { try await notes.recap(of: audiobook) }
        try await gate.reached()
        if !isUnderWay {
            #expect(try await writing.value.unit == .part)
            #expect(notes.told(.brief, of: audiobook) != nil)
        }
        audiobook.chapters = (0..<5).map {
            ChapterModel(title: "\($0)", chapterNumber: Int16($0), startTime: Double($0) * 1_500, endTime: Double($0 + 1) * 1_500)
        }
        #expect(notes.told(.brief, of: audiobook) == nil)
        gate.open()
        if isUnderWay { #expect(try await writing.value.unit == .chapter) }
        let recap = try await notes.recap(of: audiobook)
        #expect(recap.unit == .chapter)
        #expect(notes.told(.brief, of: audiobook) == recap)
    }

    @Test("A download brings chapters while the story is written: it is told in chapters to its end")
    func storyDuringTheDownload() async throws {
        withoutChapters()
        try await prepared()
        let gate = Gate()
        notes.mind = { Scribe(gate: gate, answers: { _ in "Under the Sea\n\(Self.told(1))" }) }
        let writing = Task { try await notes.story(of: audiobook) }
        // Its parts are written, and the one under way is to come.
        try await gate.reached()
        audiobook.chapters = (0..<5).map {
            ChapterModel(title: "\($0)", chapterNumber: Int16($0), startTime: Double($0) * 1_500, endTime: Double($0 + 1) * 1_500)
        }
        gate.open()
        let story = try await writing.value
        #expect(story.unit == .chapter)
        #expect(!story.headings.values.contains(RecapUnit.part.whereYouAre(3)))
        #expect(notes.told(.full, of: audiobook) == story)
    }

    @Test("A part of the story written before the download is kept, by the numbers of the chapters it brought")
    func keptPartIsNumberedAgain() async throws {
        withoutChapters()
        // No note on the first half hour.
        notes.mind = { Scribe(failures: [1: .unwritable], answers: { _ in "Under the Sea\n\(Self.told(2))" }) }
        try await prepared()
        #expect(try await notes.story(of: audiobook).chapters.first == 2)
        // It was two chapters; the second half hour is the third one.
        audiobook.chapters = zip([0.0, 900, 1_800, 3_600], [900.0, 1_800, 3_600, 7_500]).enumerated().map {
            ChapterModel(title: "\($0)", chapterNumber: Int16($0), startTime: $1.0, endTime: $1.1)
        }
        notes.mind = { Scribe(answers: { _ in "Elsewhere\nNobody knows." }) }
        let story = try await notes.story(of: audiobook)
        #expect(story.sentences.first == Self.told(2) && story.chapters.first == 3)
    }

    @Test("Asked about it, whoever answers is told of parts, not of chapters")
    func partsInRequests() {
        let book = RecapBook(title: "Dune", unit: .part)
        let request = Scribe().answer(to: "Who is Paul?", before: [], from: [(3, "Paul fights.")], in: book)
        #expect(request.contains("Part 3: Paul fights.") && request.contains("nothing about it up to part 3"))
        #expect(!request.lowercased().contains("chapter"))
    }
}
