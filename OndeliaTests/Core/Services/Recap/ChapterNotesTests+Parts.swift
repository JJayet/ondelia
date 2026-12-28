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
        // A jump is not listening.
        notes.played(audiobook, to: 5_500)
        #expect(!notes.isWriting(about: audiobook.id))
    }

    @Test("Asked about it, whoever answers is told of parts, not of chapters")
    func partsInRequests() {
        let book = RecapBook(title: "Dune", unit: .part)
        let request = Scribe().answer(to: "Who is Paul?", before: [], from: [(3, "Paul fights.")], in: book)
        #expect(request.contains("Part 3: Paul fights.") && request.contains("nothing about it up to part 3"))
        #expect(!request.lowercased().contains("chapter"))
    }
}
