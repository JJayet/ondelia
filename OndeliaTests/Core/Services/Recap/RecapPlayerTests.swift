import Foundation
@testable import Isora
import LibraryModels
import MediaPlayer
import SwiftData
import Testing

@Suite("Playing the recap")
@MainActor
struct RecapPlayerTests {
    private final class Stage: RecapStage {
        var currentAudiobook: AudiobookModel?
        var plays = 0
        var opened = 0
        /// Where the sound takes its time to be turned on.
        var gate: Gate?

        func openForRecap(_ audiobook: AudiobookModel) { (currentAudiobook, opened) = (audiobook, opened + 1) }
        func activateAudioSession() async { await gate?.pass() }
        func startPlaybackAfterOpeningBook() { plays += 1 }
        func recapDidChange() {}
    }

    /// Says a sentence for as long as the test wants.
    private final class Voice: RecapVoice {
        var said: [String] = []
        var isPaused = false
        private(set) var onWord: (@MainActor (Int) -> Void)?
        private var onEnd: (@MainActor () -> Void)?

        func say(
            _ sentence: String, in language: String, onWord: @escaping @MainActor (Int) -> Void,
            onEnd: @escaping @MainActor () -> Void
        ) {
            said.append(sentence)
            self.onWord = onWord
            isPaused = false
            self.onEnd = onEnd
        }

        func pause() { isPaused = true }
        func resume() { isPaused = false }
        func stop() { onEnd = nil }

        func finish() {
            let ended = onEnd
            onEnd = nil
            ended?()
        }
    }

    /// Writes a sentence, then the rest once `isDone`, or fails if `breaks`.
    private struct SlowScribe: RecapMind {
        let writer = ChapterNoteModel.Writer.device
        let version = 1
        let room = 9_000
        var breaks = false
        let isDone: @MainActor @Sendable () -> Bool

        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String { "" }
        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String {
            await soFar("Nemo dives. Ned")
            while await !isDone() { try await Task.sleep(for: .milliseconds(5)) }
            if breaks { throw RecapFailure.later }
            return "Nemo dives. Ned plots."
        }
        func answer(_ request: String, soFar: SoFar?) async throws -> String { "" }
    }

    private final class Pen { var isDone = false }

    private struct Scribe: RecapMind {
        let writer = ChapterNoteModel.Writer.device
        let version = 1
        let room = 9_000
        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String { "Nemo dives." }
        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String {
            "Nemo dives. Ned plots. The sea is calm."
        }
        func answer(_ request: String, soFar: SoFar?) async throws -> String { "Under the Sea\nNemo dives." }
    }

    private let controller = SwiftDataController.inMemory()
    private let stage = Stage()
    private let voice = Voice()
    private let audiobook = AudiobookModel(title: "Vingt mille lieues", duration: 1_200, currentPosition: 600)
    private let notes: ChapterNotes
    private let player: RecapPlayer

    init() {
        notes = ChapterNotes(store: controller, files: .temporaryDirectory.appending(path: "recaps-\(UUID().uuidString)"))
        controller.context.insert(audiobook)
        audiobook.chapters = [
            ChapterModel(title: "One", chapterNumber: 0, startTime: 0, endTime: 600),
            ChapterModel(title: "Two", chapterNumber: 1, startTime: 600, endTime: 1_200)
        ]
        controller.context.insert(ChapterNoteModel(
            audiobookID: audiobook.id, start: 0, end: 600, text: "Nemo dives.", language: "en", writer: .device, writerVersion: 1
        ))
        notes.audio = { _ in nil }
        notes.mind = { Scribe() }
        player = RecapPlayer(audio: stage, notes: notes, voice: voice)
    }

    private func started() async throws {
        player.start(audiobook)
        for _ in 0..<300 where player.state == .preparing { try await Task.sleep(for: .milliseconds(10)) }
        try #require(player.state == .speaking)
    }

    @Test("Every sentence in turn, then the audiobook")
    func playsThrough() async throws {
        try await started()
        #expect(player.fraction == 0)
        voice.finish()
        voice.finish()
        #expect(voice.said == ["Nemo dives.", "Ned plots.", "The sea is calm."])
        #expect(stage.plays == 0)
        voice.finish()
        #expect(stage.plays == 1)
        #expect(!player.isActive)
        #expect(player.wentOn)
        #expect(player.replayable == audiobook.id)
    }

    @Test("The first sentence is said while the next is written; the voice waits for it, and not when paused")
    func saysAsItIsWritten() async throws {
        let pen = Pen()
        notes.mind = { SlowScribe { pen.isDone } }
        try await started()
        #expect(voice.said == ["Nemo dives."])
        #expect(player.timeLeft > 30)
        voice.finish()
        #expect(player.isWaiting && player.isActive && stage.plays == 0)
        player.pause()
        pen.isDone = true
        for _ in 0..<300 where player.recap?.sentences.count != 2 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(voice.said.count == 1)
        player.resume()
        #expect(voice.said == ["Nemo dives.", "Ned plots."])
        #expect(!player.isWaiting)
        // The whole of it is known a moment after its last sentence.
        for _ in 0..<300 where notes.ready[audiobook.id] == nil { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(50))
        voice.finish()
        #expect(stage.plays == 1)
    }

    @Test("Cut short after its first sentence, the audiobook follows; closed, nothing more is said")
    func breaksOff() async throws {
        let pen = Pen()
        notes.mind = { SlowScribe(breaks: true) { pen.isDone } }
        try await started()
        voice.finish()
        pen.isDone = true
        for _ in 0..<300 where stage.plays == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(stage.plays == 1)

        let other = Pen()
        notes.mind = { SlowScribe { other.isDone } }
        try await started()
        player.end()
        other.isDone = true
        for _ in 0..<300 where notes.ready[audiobook.id] == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!player.isActive && player.recap == nil)
        #expect(voice.said == ["Nemo dives.", "Nemo dives."])
    }

    @Test("A sentence tapped is said again; pausing keeps the place")
    func controls() async throws {
        try await started()
        player.go(to: 2)
        #expect(player.index == 2)
        player.back()
        #expect(voice.said.last == "Ned plots.")
        player.toggle()
        #expect(player.state == .paused && voice.isPaused)
        player.toggle()
        #expect(player.state == .speaking && !voice.isPaused)
        player.back()
        player.back()
        #expect(player.index == 0)
    }

    @Test("Skipped, it can be heard again; closed, the audiobook stays quiet")
    func skipAndClose() async throws {
        try await started()
        player.goOnWithBook()
        #expect(stage.plays == 1)
        #expect(player.isPreviousTrack)
        player.replay()
        for _ in 0..<300 where player.state == .preparing { try await Task.sleep(for: .milliseconds(10)) }
        #expect(player.isActive(for: audiobook))
        #expect(voice.said == ["Nemo dives.", "Nemo dives."])
        player.end()
        #expect(stage.plays == 1)
        #expect(!player.wentOn)
        #expect(player.replayable == nil)
    }

    @Test("On its page, the end shows for a moment; the audiobook waits while something else is read")
    func ends() async throws {
        try await started()
        voice.onWord?(5)
        #expect(player.spoken == 5 && player.fraction > 0.4 && player.fraction < 0.5)
        player.isOnScreen = true
        player.isHeld = true
        player.go(to: 2)
        #expect(player.spoken == 0)
        voice.finish()
        #expect(player.state == .ended && stage.plays == 0)
        try await Task.sleep(for: RecapPlayer.lastWord + .milliseconds(200))
        #expect(player.state == .ended && stage.plays == 0)
        player.toggle()
        #expect(player.state == .speaking && player.index == 0)
        player.isHeld = false
        player.go(to: 2)
        voice.finish()
        for _ in 0..<300 where stage.plays == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(stage.plays == 1 && player.wentOn)
    }

    @Test("The long one starts from the sentence tapped")
    func full() async throws {
        audiobook.currentPosition = 610
        player.start(audiobook, .full, at: 0, inPage: true)
        for _ in 0..<300 where player.state == .preparing { try await Task.sleep(for: .milliseconds(10)) }
        #expect(player.length == .full && player.isInPage)
        #expect(player.recap?.headings[0] == "Under the Sea")
        #expect(voice.said == ["Nemo dives."])
    }

    @Test("A call pauses it and it comes back; headphones pulled out only pause it")
    func interruptions() async throws {
        try await started()
        #expect(player.interrupt(resumes: true))
        #expect(player.state == .paused)
        player.interruptionEnded()
        #expect(player.state == .speaking)
        #expect(player.interrupt(resumes: false))
        player.interruptionEnded()
        #expect(player.state == .paused)
        // Paused during the call, it stays so after it.
        player.resume()
        #expect(player.interrupt(resumes: true))
        player.pause()
        player.interruptionEnded()
        #expect(player.state == .paused)
        player.end()
        #expect(!player.interrupt(resumes: true))
    }

    @Test("Interrupted or paused right after its last word, the audiobook does not start by itself")
    func interruptedAtTheEnd() async throws {
        try await started()
        player.isOnScreen = true
        func end() {
            player.go(to: 2)
            voice.finish()
        }
        end()
        #expect(player.interrupt(resumes: false))
        try await Task.sleep(for: RecapPlayer.lastWord + .milliseconds(200))
        player.interruptionEnded()
        #expect(player.state == .ended && stage.plays == 0)
        end()
        player.pause()
        try await Task.sleep(for: RecapPlayer.lastWord + .milliseconds(200))
        #expect(player.state == .ended && stage.plays == 0)
        // A call: the audiobook goes on after it.
        end()
        #expect(player.interrupt(resumes: true))
        #expect(stage.plays == 0)
        player.interruptionEnded()
        #expect(stage.plays == 1)
    }

    @Test("The lock screen shows it as a track")
    func nowPlaying() async throws {
        #expect(player.nowPlayingInfo == nil)
        try await started()
        voice.finish()
        let info = try #require(player.nowPlayingInfo)
        #expect(info[MPMediaItemPropertyArtist] as? String == "Vingt mille lieues")
        #expect(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1)
        let elapsed = try #require(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double)
        #expect(abs(elapsed - Recap.seconds(toSay: "Nemo dives.")) < 0.001)
    }

    @Test("Nobody to write it: it says so, and the audiobook is one tap away")
    func fails() async throws {
        notes.mind = { nil }
        player.start(audiobook)
        for _ in 0..<300 where player.state == .preparing { try await Task.sleep(for: .milliseconds(10)) }
        #expect(player.state == .failed(.unavailable))
        player.goOnWithBook()
        #expect(stage.plays == 1)
        #expect(player.replayable == nil)
    }

    @Test("Asked for by voice, it is being said by the time the listener is told that it is")
    func tellsOnceTheSoundIsOn() async throws {
        let gate = Gate()
        stage.gate = gate
        let telling = Task {
            try await player.tell(audiobook, .brief)
            return voice.said.count
        }
        try await gate.reached()
        // The recap is written long before.
        for _ in 0..<300 where notes.ready[audiobook.id] == nil { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(50))
        gate.open()
        #expect(try await telling.value == 1)
        #expect(player.state == .speaking)
    }

    /// Fails once it is let through.
    private struct Stuck: RecapMind {
        let writer = ChapterNoteModel.Writer.device
        let version = 1
        let room = 9_000
        let gate: Gate

        func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String { "" }
        func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String {
            await gate.pass()
            throw RecapFailure.later
        }
        func answer(_ request: String, soFar: SoFar?) async throws -> String { "" }
    }

    @Test("Asked for twice by voice, the first one leaves the second to say that it failed")
    func toldTwice() async throws {
        let gate = Gate()
        notes.mind = { Stuck(gate: gate) }
        let first = Task { try await player.tell(audiobook, .brief) }
        try await gate.reached()
        let second = Task { try await player.tell(audiobook, .brief) }
        for _ in 0..<500 where stage.opened < 2 { try await Task.sleep(for: .milliseconds(5)) }
        try #require(stage.opened == 2)
        gate.open()
        await #expect(throws: Never.self) { try await first.value }
        await #expect(throws: RecapFailure.later) { try await second.value }
        #expect(!player.isActive)
    }

    @Test("Asked for by voice, it is said, or it throws why it is not")
    func tells() async throws {
        audiobook.currentPosition = 900
        notes.mind = { nil }
        await #expect(throws: RecapFailure.unavailable) { try await player.tell(audiobook, .lately) }
        #expect(!player.isActive)
        notes.mind = { Scribe() }
        notes.audio = { RecapAudio(audiobookID: $0.id, url: URL(filePath: "/dev/null"), duration: $0.duration, language: nil) }
        notes.openEar = { _, _ in { _ in Array(repeating: "word", count: 60).joined(separator: " ") } }
        try await player.tell(audiobook, .lately)
        for _ in 0..<300 where voice.said.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(player.length == .lately)
        #expect(voice.said.count == 1)
    }
}
