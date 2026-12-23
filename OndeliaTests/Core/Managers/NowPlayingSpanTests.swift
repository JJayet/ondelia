import Foundation
import LibraryModels
import Testing
@testable import Isora

@Suite("Now Playing span")
@MainActor
struct NowPlayingSpanTests {
    private let chapters = [
        ChapterModel(chapterNumber: 1, startTime: 0, endTime: 600),
        ChapterModel(chapterNumber: 2, startTime: 600, endTime: 1_500)
    ]

    @Test("Spans the chapter around the playhead by default")
    func chapterSpan() {
        let span = GlobalAudioManager.nowPlayingSpan(at: 900, duration: 1_500, chapters: chapters, scrubsBook: false)
        #expect(span == 600...1_500)
    }

    @Test("Spans the book when the player was switched to it")
    func bookSpan() {
        let span = GlobalAudioManager.nowPlayingSpan(at: 900, duration: 1_500, chapters: chapters, scrubsBook: true)
        #expect(span == 0...1_500)
    }

    @Test("Falls back to the book without chapters")
    func noChapters() {
        let span = GlobalAudioManager.nowPlayingSpan(at: 900, duration: 1_500, chapters: [], scrubsBook: false)
        #expect(span == 0...1_500)
    }
}
