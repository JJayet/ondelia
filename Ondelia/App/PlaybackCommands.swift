import Foundation
import LibraryModels
import NowPlayingShared
import SwiftData

/// Transport commands that may arrive before anything is loaded — from a widget, Control Center
/// or Siri, with the app cold-launched into the background to serve them.
///
/// The audio engine only exists in the app process, so every one of these paths has to be able
/// to wait for the store and pick the book back up on its own.
@MainActor
enum PlaybackCommands {
    /// The book the transport should act on: whatever is loaded, else the most recently played.
    /// Returns nil when the store failed to open or the library is empty. Without the audio session,
    /// it only shows: other apps' audio keeps playing.
    @discardableResult
    static func loadedBook(activatesSession: Bool = true) async -> AudiobookModel? {
        let store = SwiftDataController.shared
        await store.whenLoaded()
        guard store.isLoaded else { return nil }

        let audio = GlobalAudioManager.shared
        if let current = audio.currentAudiobook { return current }

        var descriptor = FetchDescriptor<AudiobookModel>(
            sortBy: [SortDescriptor(\.lastPlayed, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        guard let book = try? store.context.fetch(descriptor).first else { return nil }
        audio.loadAudiobook(book, activatesSession: activatesSession)
        return book
    }

    /// Opens the book in progress at launch, paused, so Play starts as fast as it does from
    /// Control Center. Leaves the audio session off: other apps' audio keeps playing.
    static func preloadBookInProgress() {
        let audio = GlobalAudioManager.shared
        guard audio.currentAudiobook == nil,
              !ProcessInfo.processInfo.arguments.contains("--uitesting") else { return }
        var descriptor = FetchDescriptor<AudiobookModel>(sortBy: [SortDescriptor(\.lastPlayed, order: .reverse)])
        descriptor.fetchLimit = 1
        // Only the last book listened to, and only while it is under way.
        guard let book = try? SwiftDataController.shared.context.fetch(descriptor).first,
              !book.isFinished, book.currentPosition > 0 else { return }
        audio.loadAudiobook(book, activatesSession: false)
    }

    /// The book a media intent names: by donated identifier, else by title. Naming none means
    /// the one that would resume anyway; naming one the Library does not hold finds nothing,
    /// rather than starting another. Waits for the store, since Siri can cold-launch the app.
    static func book(identifier: String?, named name: String?) async -> AudiobookModel? {
        let store = SwiftDataController.shared
        await store.whenLoaded()
        guard store.isLoaded else { return nil }

        if let identifier, let id = UUID(uuidString: identifier) {
            let descriptor = FetchDescriptor<AudiobookModel>(
                predicate: #Predicate<AudiobookModel> { $0.id == id }
            )
            if let match = try? store.context.fetch(descriptor).first { return match }
        }
        if let name, !words(in: name).isEmpty {
            // Most recently played first, which settles a tie.
            let descriptor = FetchDescriptor<AudiobookModel>(sortBy: [SortDescriptor(\.lastPlayed, order: .reverse)])
            return bestMatch(for: name, in: (try? store.context.fetch(descriptor)) ?? [])
        }
        // Deleted since it was donated, say.
        guard identifier == nil else { return nil }
        return await loadedBook()
    }

    /// The audiobook whose title is closest to `name` as it was spoken, so without case, accents
    /// or punctuation. Nil when no title resembles it. The first of equals wins.
    static func bestMatch(for name: String, in audiobooks: [AudiobookModel]) -> AudiobookModel? {
        let wanted = words(in: name)
        guard !wanted.isEmpty else { return nil }
        func score(_ audiobook: AudiobookModel) -> Int {
            let title = words(in: audiobook.title ?? "")
            guard !title.isEmpty else { return 0 }
            if title == wanted { return 4 }
            if title.starts(with: wanted) { return 3 }
            if title.contains(wanted) { return 2 }
            // "The Hobbit by Tolkien" says more than the title does.
            return wanted.starts(with: title) ? 1 : 0
        }
        var best: (audiobook: AudiobookModel, score: Int)?
        for audiobook in audiobooks {
            let score = score(audiobook)
            if score > best?.score ?? 0 { best = (audiobook, score) }
        }
        return best?.audiobook
    }

    private static func words(in text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    /// Loads a book and starts it. `loadAudiobook` is asynchronous, so the play is queued
    /// through the autoplay the manager already keeps for this case.
    /// `mayRecap` where nobody looks at a screen: "Previously…" first, if the listener chose that.
    static func play(_ audiobook: AudiobookModel, mayRecap: Bool = false) {
        if mayRecap, RecapPlayer.shared.startsInstead(of: audiobook) { return }
        let audio = GlobalAudioManager.shared
        audio.loadAudiobook(audiobook)
        audio.resumePlayback()
    }

    /// One step up or down the player's speed list, clamped at the ends.
    static func stepSpeed(by step: Int) {
        let audio = GlobalAudioManager.shared
        audio.setPlaybackRate(PlaybackSpeed.choice(from: audio.getPlaybackRate(), by: step))
    }

    /// A bookmark at the playhead, named by its time. Shared by CarPlay and the keyboard.
    static func addBookmark() {
        let audio = GlobalAudioManager.shared
        guard let book = audio.currentAudiobook else { return }
        let time = audio.getCurrentTime()
        AudiobookManager.shared.createBookmark(for: book, at: time, title: BookmarkModel.defaultTitle(at: time))
        announceBookmark()
    }

    /// For VoiceOver: nothing in sight changes, or a symbol for a moment.
    static func announceBookmark() {
        GlobalAudioManager.shared.announce(NSLocalizedString("Bookmark added", comment: "Read out loud: a bookmark was just added"))
    }

    /// Plays or pauses, as asked: a control that showed an old state does what it said it would.
    static func setPlaying(_ playing: Bool) async {
        guard await loadedBook() != nil else { return }
        let audio = GlobalAudioManager.shared
        if playing {
            if !audio.isPlaying() || audio.isLoading { audio.resumePlayback() }
        } else if audio.isPlaying() || audio.isLoading || audio.isWaiting
                    || PassagePlayer.shared.passage != nil || RecapPlayer.shared.isActive {
            audio.remotePause()
        }
    }

    static func perform(_ command: PlaybackCommand) async {
        guard await loadedBook() != nil else { return }
        let audio = GlobalAudioManager.shared
        let recap = RecapPlayer.shared
        switch command {
        // The audiobook is paused behind it.
        case .toggle where PassagePlayer.shared.passage != nil: audio.remoteToggle()
        case .toggle: recap.isActive ? recap.toggle() : audio.togglePlayback()
        case .skipForward: recap.isActive ? recap.forward() : audio.skipForward()
        case .skipBackward: recap.isActive ? recap.back() : audio.skipBackward()
        }
    }
}
