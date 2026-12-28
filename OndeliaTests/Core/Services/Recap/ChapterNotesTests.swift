import Foundation
@testable import Isora
import LibraryModels
import SwiftData
import Testing

@Suite("Chapter notes, and the recap made of them")
@MainActor
struct ChapterNotesTests {
    /// Writes what it was told, so a test can see it.
    struct Scribe: RecapMind {
        var writer = ChapterNoteModel.Writer.device
        let version = 1
        /// The chapters it fails on, and how.
        var failures: [Int: RecapFailure] = [:]
        /// Where it stops before it writes a recap.
        var gate: Gate?
        /// What it answers to anything else.
        var answers: @Sendable (String) throws -> String = { _ in "" }
        let room = 9_000
        var textRoom = 0

        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String {
            if let failure = failures[chapter.number] { throw failure }
            return ChapterNotesTests.told(chapter.number)
        }

        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String {
            // The first note is written, the second one begun.
            await soFar(notes[0] + " Then")
            await gate?.pass()
            return notes.joined(separator: " ")
        }

        func answer(_ request: String, soFar: SoFar?) async throws -> String { try answers(request) }
    }

    /// In words: a figure before a full stop may not end a sentence.
    nonisolated static func told(_ number: Int, name: String = "Ned Lande") -> String {
        "\(name) dives in part \(["one", "two", "three", "four", "five"][number - 1])."
    }

    private let controller = SwiftDataController.inMemory()
    let notes: ChapterNotes
    /// Five chapters of ten minutes, the listener at the start of the fifth.
    let audiobook: AudiobookModel

    init() {
        let files = URL.temporaryDirectory.appending(path: "recaps-\(UUID().uuidString)")
        notes = ChapterNotes(store: controller, files: files)
        audiobook = AudiobookModel(title: "Vingt mille lieues", author: "Jules Verne", duration: 3_000)
        controller.context.insert(audiobook)
        audiobook.chapters = (0..<5).map {
            ChapterModel(title: "Chapter \($0 + 1)", chapterNumber: Int16($0), startTime: Double($0) * 600, endTime: Double($0 + 1) * 600)
        }
        audiobook.currentPosition = 2_400
        audiobook.lastPlayed = Date(timeIntervalSinceNow: -12 * 24 * 3600)
        notes.audio = { RecapAudio(audiobookID: $0.id, url: URL(filePath: "/dev/null"), duration: $0.duration, language: nil) }
        notes.openEar = { _, _ in { _ in Array(repeating: "word", count: 60).joined(separator: " ") } }
        notes.mind = { Scribe() }
    }

    func prepared() async throws {
        notes.prepare(audiobook)
        for _ in 0..<500 where notes.isWriting(about: audiobook.id) { try await Task.sleep(for: .milliseconds(10)) }
        try #require(!notes.isWriting(about: audiobook.id))
    }

    private var written: [String] { notes.notes(for: audiobook.id).sorted { $0.range.lowerBound < $1.range.lowerBound }.map(\.text) }

    @Test("Every chapter heard gets a note, once, and nothing past the listener")
    func prepares() async throws {
        #expect(notes.unwritten(in: audiobook).map(\.number) == [1, 2, 3, 4])
        try await prepared()
        #expect(written == (1...4).map { Self.told($0) })
        #expect(notes.unwritten(in: audiobook).isEmpty)
        try await prepared()
        #expect(written.count == 4)
    }

    @Test("A chapter that cannot be told says so and is left out; one that has to wait is not marked")
    func failures() async throws {
        notes.mind = { Scribe(failures: [3: .unwritable]) }
        try await prepared()
        #expect(written == [Self.told(1), Self.told(2), "", Self.told(4)])
        #expect(notes.problem == nil)
        #expect(try await notes.recap(of: audiobook).sentences == [Self.told(1), Self.told(2), Self.told(4)])

        audiobook.currentPosition = 3_000
        notes.mind = { Scribe(failures: [5: .later]) }
        try await prepared()
        #expect(notes.problem == .later)
        #expect(notes.unwritten(in: audiobook).map(\.number) == [5])
    }

    @Test("Silence makes no note")
    func silence() async throws {
        notes.openEar = { _, _ in { _ in "la la la" } }
        try await prepared()
        #expect(written == ["", "", "", ""])
        #expect(!notes.offersRecap(of: audiobook))
    }

    @Test("The recap ends with the part of the chapter under way, and is written once")
    func recap() async throws {
        try await prepared()
        audiobook.currentPosition = 2_700
        let recap = try await notes.recap(of: audiobook)
        #expect(recap.sentences.last == Self.told(5))
        #expect(recap.position == 2_700)
        notes.mind = { nil }
        #expect(try await notes.recap(of: audiobook) == recap)
        // Half a minute back on resuming changes nothing; another chapter does.
        audiobook.currentPosition = 2_670
        #expect(try await notes.recap(of: audiobook) == recap)
        audiobook.currentPosition = 1_300
        await #expect(throws: RecapFailure.unavailable) { try await notes.recap(of: audiobook) }
    }

    @Test("What is written of it can be said before the rest, and before the last part is heard")
    func drafts() async throws {
        try await prepared()
        let gate = Gate()
        hear(through: gate)
        audiobook.currentPosition = 2_700
        let recap = Task { try await notes.recap(of: audiobook) }
        try await gate.reached()
        for _ in 0..<500 where notes.drafts[audiobook.id]?.sentences.count != 4 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(notes.drafts[audiobook.id]?.sentences == (1...4).map { Self.told($0) })
        #expect(notes.ready.isEmpty)
        gate.open()
        #expect(try await recap.value.sentences == (1...5).map { Self.told($0) })
        #expect(notes.drafts.isEmpty)
    }

    @Test("A chapter is heard while the one before it is written, and one that waits is not lost")
    func hearsAhead() async throws {
        let id = audiobook.id
        var heard: [TimeInterval] = []
        var written = 0
        notes.openEar = { _, _ in
            { range in
                heard.append(range.lowerBound)
                if heard.count == 2 { written = notes.notes(for: id).count }
                return Array(repeating: "word", count: 60).joined(separator: " ")
            }
        }
        try await prepared()
        // The last chapter first: the one before it was asked for with no note there yet.
        #expect(heard == [1_800, 1_200, 600, 0])
        #expect(written == 0)
    }

    @Test("Every five minutes played are heard as they pass, once")
    func played() async throws {
        var heard: [Range<TimeInterval>] = []
        notes.openEar = { _, _ in
            { range in
                heard.append(range)
                return ""
            }
        }
        for position in [2_402.0, 2_699, 2_701, 2_705, 2_720] {
            notes.played(audiobook, to: position)
            for _ in 0..<100 where notes.listening != nil { try await Task.sleep(for: .milliseconds(5)) }
        }
        #expect(heard == [2_400..<2_700])
    }

    @Test("Offered after the days chosen, never for a finished audiobook")
    func offers() async throws {
        // Without notes, its page offers to write them, if somebody can.
        #expect(notes.offersRecap(of: audiobook))
        notes.mind = { nil }
        #expect(!notes.offersRecap(of: audiobook))
        notes.mind = { Scribe() }
        try await prepared()
        #expect(notes.offersRecap(of: audiobook))
        audiobook.lastPlayed = Date()
        #expect(!notes.offersRecap(of: audiobook))
        audiobook.lastPlayed = Date(timeIntervalSinceNow: -12 * 24 * 3600)
        audiobook.isFinished = true
        #expect(!notes.offersRecap(of: audiobook))
    }

    @Test("A play nobody waits on has the recap of the same chapter, or none")
    func atOnce() async throws {
        try await prepared()
        #expect(notes.recapAtOnce(of: audiobook) == nil)
        _ = try await notes.recap(of: audiobook)
        #expect(notes.recapAtOnce(of: audiobook) != nil)
        audiobook.currentPosition = 2_900
        #expect(notes.recapAtOnce(of: audiobook)?.position == 2_400)
        audiobook.currentPosition = 1_000
        #expect(notes.recapAtOnce(of: audiobook) == nil)
    }

    @Test("A name put right is right in the recap, kept or yet to come")
    func names() async throws {
        try await prepared()
        _ = try await notes.recap(of: audiobook)
        notes.fix("Ned Lande", as: "Ned Land", in: audiobook.id)
        #expect(notes.ready[audiobook.id]?.sentences.first == Self.told(1, name: "Ned Land"))
        #expect(try await notes.recap(of: audiobook).sentences.first == Self.told(1, name: "Ned Land"))
        audiobook.currentPosition = 2_900
        #expect(try await notes.recap(of: audiobook).sentences.last == Self.told(5, name: "Ned Land"))
    }

    /// Chapters are heard as before, once `gate` opens.
    private func hear(through gate: Gate) {
        notes.openEar = { _, _ in
            { _ in
                await gate.pass()
                return Array(repeating: "word", count: 60).joined(separator: " ")
            }
        }
    }

    @Test("Going back while it is written makes another, that tells nothing of what follows")
    func goesBack() async throws {
        try await prepared()
        let gate = Gate()
        hear(through: gate)
        audiobook.currentPosition = 2_700
        let first = Task { try await notes.recap(of: audiobook) }
        try await gate.reached()
        audiobook.currentPosition = 1_250
        let second = Task { try await notes.recap(of: audiobook) }
        gate.open()
        for recap in [try await first.value, try await second.value] {
            #expect(recap.position == 1_250)
            #expect(recap.sentences == [Self.told(1), Self.told(2)])
        }
        #expect(notes.ready[audiobook.id]?.position == 1_250)
    }

    @Test("Deleted while it is written, an audiobook leaves no recap and no note behind")
    func deletedMeanwhile() async throws {
        try await prepared()
        let id = audiobook.id
        let gate = Gate()
        notes.mind = { Scribe(gate: gate) }
        audiobook.currentPosition = 2_700
        let recap = Task { try await notes.recap(of: audiobook) }
        try await gate.reached()
        notes.forget(id)
        controller.context.delete(audiobook)
        controller.save()
        gate.open()
        await #expect(throws: CancellationError.self) { try await recap.value }
        #expect(notes.ready.isEmpty)
        let files = try? FileManager.default.contentsOfDirectory(atPath: notes.files.path)
        #expect(files?.isEmpty ?? true)
    }

    @Test("Deleted while its notes are written, an audiobook is not read again")
    func deletedWhileCatchingUp() async throws {
        let id = audiobook.id
        let gate = Gate()
        hear(through: gate)
        notes.prepare(audiobook)
        let catchingUp = Task { await notes.catchUp(on: audiobook) }
        try await gate.reached()
        notes.forget(id)
        controller.context.delete(audiobook)
        controller.save()
        // Still writing, it looks at the audiobook twice a second.
        await catchingUp.value
        gate.open()
        for _ in 0..<500 where notes.isWriting(about: id) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!notes.isWriting(about: id))
        #expect(notes.notes(for: id).isEmpty)
    }

    @Test("Back to this device while chapters are heard: none of them goes to ChatGPT")
    func writerChanges() async throws {
        let gate = Gate()
        hear(through: gate)
        notes.mind = { Scribe(writer: .chatGPT) }
        notes.prepare(audiobook)
        try await gate.reached()
        notes.mind = { Scribe() }
        gate.open()
        for _ in 0..<500 where notes.isWriting(about: audiobook.id) { try await Task.sleep(for: .milliseconds(10)) }
        let writers = notes.notes(for: audiobook.id).map(\.writer)
        #expect(writers == Array(repeating: ChapterNoteModel.Writer.device.rawValue, count: 4))
    }

    @Test("Turned off while a chapter is heard, on this device or another, nothing more is heard or written")
    func turnedOff() async throws {
        let gate = Gate()
        hear(through: gate)
        var isOn = true
        notes.isOn = { isOn }
        notes.prepare(audiobook)
        try await gate.reached()
        isOn = false
        gate.open()
        for _ in 0..<500 where notes.isWriting(about: audiobook.id) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(written.isEmpty)
        notes.played(audiobook, to: 2_705)
        #expect(notes.listening == nil)
        notes.chapterEnded(in: audiobook)
        await notes.appOpened(with: audiobook)
        #expect(!notes.isWriting(about: audiobook.id))
    }

    @Test("Stopped, a recap and a story that are being written are given up, not only the notes")
    func stopsEverything() async throws {
        try await prepared()
        let gate = Gate()
        notes.mind = { Scribe(gate: gate) }
        let recap = Task { try await notes.recap(of: audiobook) }
        try await gate.reached()
        notes.stop()
        gate.open()
        await #expect(throws: CancellationError.self) { try await recap.value }
        #expect(notes.ready.isEmpty)
        #expect(notes.making.isEmpty)
    }

    @Test("Three quarters of a minute back, the recap would tell what comes next: another is written")
    func stepsBack() async throws {
        try await prepared()
        audiobook.currentPosition = 2_700
        let recap = try await notes.recap(of: audiobook)
        #expect(recap.isCurrent(at: 2_789) && !recap.isCurrent(at: 2_790))
        #expect(recap.isCurrent(at: 2_666) && !recap.isAhead(of: 2_666))
        #expect(!recap.isCurrent(at: 2_655) && recap.isAhead(of: 2_655))
        audiobook.currentPosition = 2_655
        #expect(notes.told(.brief, of: audiobook) == nil)
        #expect(try await notes.recap(of: audiobook).position == 2_655)
    }

    @Test("An audiobook that left the Library keeps no recap")
    func forgets() async throws {
        try await prepared()
        _ = try await notes.recap(of: audiobook)
        notes.forget(audiobook.id)
        #expect(notes.ready.isEmpty)
        #expect(notes.recapAtOnce(of: audiobook) == nil)
    }
}
