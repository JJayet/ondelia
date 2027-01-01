import LibraryModels
import SwiftUI
import TipKit
import UIKit

struct PlayerView: View {
    /// The book this screen was opened on. Playback can move past it — the end of a book rolls
    /// into the next one — so the screen follows whatever the engine holds, not this.
    let openedBook: AudiobookModel

    var audiobook: AudiobookModel { audioManager.currentAudiobook ?? openedBook }

    // The engine is a singleton and the view reads it straight through, as `MiniPlayerBar`
    // does. Observation tracks the properties these touch: never the playback position, which
    // moves four times a second and would run this whole screen each time. What shows it reads
    // it on its own: `AtPlayhead`, `ChapterScrubber`, `PlayerSlot`.
    let audioManager = GlobalAudioManager.shared
    let themeManager = ThemeManager.shared
    let audiobookManager = AudiobookManager.shared

    var isPlaying: Bool { audioManager.playbackState == .playing }

    @State var showingBookmarks = false
    @State var showingChapterList = false
    /// The same list, beside the fold.
    @State var showingChapterPopover = false
    /// The summary is open over the player, on this.
    @State var recap: RecapVisit?
    /// The questions about the story are, with nothing between them and the player.
    @State var questions: RecapQuestions?
    /// The chapter an answer led to, once they are gone.
    @State var chapterToSee: Int?
    /// What is being said is in the cover's place.
    @State var readsAlong = false
    /// Pointed at the cover, once.
    @State var showsReadAlongTip = false
    /// Where the cover is, for the end of the audiobook to start from.
    @State var coverFrame = CGRect.zero
    @Environment(\.dismiss) var dismiss
    @Environment(\.playerRouter) var playerRouter
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.horizontalSizeClass) var horizontalSizeClass

    var coverImage: UIImage? {
        CoverImageCache.image(for: audiobook)
    }

    /// The audiobook's chapters in order, sorted once per book.
    @State var sortedChapterCache = SortedChapterCache()

    var chapters: [ChapterModel] {
        // The count is read live, so a book whose chapters arrive or change is never served stale.
        if sortedChapterCache.audiobookID == audiobook.id,
           sortedChapterCache.chapters.count == audiobook.chapters.count {
            return sortedChapterCache.chapters
        }
        return audiobook.sortedChapters
    }

    var bookmarks: [BookmarkModel] {
        audiobook.bookmarks.sorted { $0.timestamp < $1.timestamp }
    }

    var body: some View {
        GeometryReader { geometry in
            fullPlayerView(geometry: geometry)
                // Behind its lists.
                .scaleEffect(showingChapterList || showingBookmarks ? 0.955 : 1)
                .animation(reduceMotion ? nil : Motion.view, value: showingChapterList || showingBookmarks)
        }
        .accessibilityHidden(audioManager.bookFinish != nil)
        .overlay {
            if let finish = audioManager.bookFinish {
                FinishView(finish: finish, cover: coverFrame, onClose: closePlayer).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.22), value: audioManager.bookFinish == nil)
        // One screen that never scrolls. Its lists open as sheets, which take any text size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear {
            audioManager.loadAudiobook(openedBook)
            audioManager.isPlayerOpen = true
            Task { await AppTips.playerOpened.donate() }
        }
        .onDisappear {
            audioManager.isPlayerOpen = false
            audioManager.leaveFinish()
        }
        .onChange(of: SortedChapterCache.Key(audiobook), initial: true) { _, key in
            sortedChapterCache = SortedChapterCache(audiobookID: key.audiobookID, chapters: audiobook.sortedChapters)
        }
        // Its own view: what plays next takes a pass over the library and its files to work out.
        .background { NextEntryTipUpdater(audiobook: audiobook).equatable() }
        // Equatable: the lists are not built again with the player.
        .sheet(isPresented: $showingBookmarks) {
            BookContentsView(audiobook: audiobook, opensOn: .bookmarks).equatable()
        }
        .sheet(isPresented: $showingChapterList) {
            BookContentsView(audiobook: audiobook, opensOn: .chapters).equatable()
        }
        .presentsRecap(over: playerRouter, isPlayer: true)
        .fullScreenCover(item: $recap, onDismiss: { audioManager.takeUpAgain() }) { visit in
            NavigationStack { RecapPage(audiobook: audiobook, for: visit) }
        }
        .sheet(item: $questions, onDismiss: leaveQuestions, content: questionSheet)
    }
}

// MARK: - The summary
extension PlayerView {
    func openRecap(_ entry: RecapEntry) {
        audioManager.setAside()
        // Without notes there is nothing to answer from: the page is where they are written.
        if entry == .question, ChapterNotes.shared.hasNotes(on: audiobook) {
            questions = RecapQuestions(about: audiobook)
        } else {
            recap = RecapVisit(entry: entry)
        }
    }

    private func questionSheet(_ questions: RecapQuestions) -> some View {
        RecapQuestionSheet(audiobook: audiobook, questions: questions) { chapterToSee = $0 }
            .task { await ChapterNotes.shared.getReady(on: audiobook) }
            .onDisappear { questions.stop() }
    }

    private func leaveQuestions() {
        guard let chapter = chapterToSee else { return audioManager.takeUpAgain() }
        chapterToSee = nil
        recap = RecapVisit(entry: .story, chapter: chapter)
    }
}

/// The player reads its chapters in several places; the relationship has no order of its own, so
/// each read would sort it again.
struct SortedChapterCache {
    var audiobookID: UUID?
    var chapters: [ChapterModel] = []

    struct Key: Equatable {
        let audiobookID: UUID
        let count: Int

        @MainActor
        init(_ audiobook: AudiobookModel) {
            audiobookID = audiobook.id
            count = audiobook.chapters.count
        }
    }
}
