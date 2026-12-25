import LibraryModels
import SwiftUI
import TipKit
import UIKit

struct PlayerView: View {
    /// The book this screen was opened on. Playback can move past it — the end of a book rolls
    /// into the next one — so the screen follows whatever the engine holds, not this.
    let openedBook: AudiobookModel
    /// Shown as the Now Playing pane beside the sidebar: the tab accessory is the transport and
    /// there is nothing to close, so the bottom bar and the close button stay out.
    var embedded = false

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
    @State var showingTranscription = false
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
        }
        // One screen that never scrolls. Its lists open as sheets, which take any text size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        // The room is the blurred cover under a black gradient whatever the theme, so the
        // player's type is always light-on-dark; in the light theme `.secondary` vanished.
        .environment(\.colorScheme, .dark)
        .onAppear {
            audioManager.loadAudiobook(openedBook)
            Task { await AppTips.playerOpened.donate() }
        }
        .onChange(of: SortedChapterCache.Key(audiobook), initial: true) { _, key in
            sortedChapterCache = SortedChapterCache(audiobookID: key.audiobookID, chapters: audiobook.sortedChapters)
        }
        // Its own view: what plays next takes a pass over the library and its files to work out.
        .background { NextEntryTipUpdater(audiobook: audiobook).equatable() }
        // Equatable: the lists are not built again with the player.
        .sheet(isPresented: $showingBookmarks) {
            BookContentsView(audiobook: audiobook, opensOn: .bookmarks).equatable().preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showingChapterList) {
            BookContentsView(audiobook: audiobook, opensOn: .chapters).equatable().preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showingTranscription) {
            TranscriptionView(audiobook: audiobook)
        }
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
