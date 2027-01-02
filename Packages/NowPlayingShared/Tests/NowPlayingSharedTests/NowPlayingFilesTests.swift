import Foundation
import Testing
@testable import NowPlayingShared

@Suite("What the widgets are told")
struct NowPlayingFilesTests {
    private let files: NowPlayingFiles
    private let book = NowPlayingBook(id: UUID(), title: "Dune", author: "Frank Herbert")
    private let start = Date(timeIntervalSince1970: 1_000_000)

    init() throws {
        let suite = "NowPlayingFilesTests.\(UUID().uuidString)"
        files = NowPlayingFiles(
            defaults: try #require(UserDefaults(suiteName: suite)),
            coverURL: URL.temporaryDirectory.appending(path: "\(suite).jpg")
        )
    }

    private func write(
        _ book: NowPlayingBook?, isPlaying: Bool = true, at time: TimeInterval = 100, cover: Data? = nil,
        rate: Float = 1, chapter: NowPlayingChapter? = nil
    ) {
        files.write(
            book: book, isPlaying: isPlaying, currentTime: time, duration: 1000,
            cover: cover, playbackRate: rate, chapter: chapter, now: start
        )
    }

    @Test("Before anything was played there is no title")
    func nothing() {
        #expect(files.read().title == nil)
        #expect(files.read().playbackRate == 1)
        #expect(files.read().progressPercent == 0)
    }

    @Test("A playing audiobook has moved on since it was written, at its speed and not past its end")
    func movesOn() {
        write(book, rate: 2)
        #expect(files.read(now: start.addingTimeInterval(60)).current == 220)
        #expect(files.read(now: start.addingTimeInterval(6000)).current == 1000)

        write(book, isPlaying: false)
        #expect(files.read(now: start.addingTimeInterval(60)).current == 100)
    }

    @Test("Nothing playing clears the audiobook, its chapter and its cover")
    func clears() {
        write(book, cover: Data("cover".utf8), chapter: NowPlayingChapter(title: "One", number: 1, start: 0, end: 200))
        #expect(files.read(now: start).cover == Data("cover".utf8))
        #expect(files.read(now: start).chapter?.title == "One")

        write(nil, isPlaying: false)
        let snapshot = files.read(now: start)
        #expect(snapshot.title == nil)
        #expect(snapshot.chapter == nil)
        #expect(snapshot.cover == nil)
    }

    @Test("Progress is the chapter's, or the audiobook's without one")
    func progress() {
        write(book, chapter: NowPlayingChapter(title: nil, number: 1, start: 0, end: 200))
        #expect(files.read(now: start).progressPercent == 50)
        #expect(files.read(now: start).remainingInBook == 900)
        #expect(files.read(now: start).advanced(by: 100).progressPercent == 100)

        write(book)
        #expect(files.read(now: start).progressPercent == 10)

        // A file can leave out where its last chapter ends.
        write(book, chapter: NowPlayingChapter(title: nil, number: 2, start: 50, end: 0))
        #expect(files.read(now: start).progressPercent == 10)
        #expect(files.read(now: start).measuredChapter == nil)
        #expect(files.read(now: start).chapter?.number == 2)
    }

    @Test("A paused audiobook does not advance")
    func paused() {
        write(book, isPlaying: false)
        #expect(files.read(now: start).advanced(by: 100).current == 100)
    }

    @Test("A command is taken once, and not when the app hears it too late")
    func commands() {
        files.leave(.skipForward, now: start)
        #expect(files.takeCommand(now: start.addingTimeInterval(5)) == .skipForward)
        #expect(files.takeCommand(now: start.addingTimeInterval(5)) == nil)

        files.leave(.toggle, now: start)
        #expect(files.takeCommand(now: start.addingTimeInterval(31)) == nil)
        #expect(files.takeCommand(now: start) == nil)
    }
}
