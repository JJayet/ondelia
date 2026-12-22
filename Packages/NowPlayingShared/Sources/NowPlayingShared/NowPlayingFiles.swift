import Foundation

/// The store's contents, wherever they are: the app group for the apps, a suite of its own for
/// a test. The keys are fixed, since an updated app meets a widget that is still the old one.
struct NowPlayingFiles {
    let defaults: UserDefaults
    let coverURL: URL?

    private enum Key {
        static let title = "np_title"
        static let author = "np_author"
        static let isPlaying = "np_isPlaying"
        static let currentTime = "np_currentTime"
        static let duration = "np_duration"
        static let updatedAt = "np_updatedAt"
        static let playbackRate = "np_playbackRate"
        static let coverStamp = "np_coverStamp"
        static let chapterTitle = "np_chapterTitle"
        static let chapterStart = "np_chapterStart"
        static let chapterEnd = "np_chapterEnd"
        static let chapterNumber = "np_chapterNumber"
        static let command = "playback_command"
        static let commandDate = "playback_command_created_at"
    }

    /// How long a command may wait for the app to hear it.
    static let commandLifetime: TimeInterval = 30

    // MARK: - What is playing

    func write(
        book: NowPlayingBook?,
        isPlaying: Bool,
        currentTime: TimeInterval,
        duration: TimeInterval,
        cover: Data?,
        playbackRate: Float,
        chapter: NowPlayingChapter?,
        now: Date = Date()
    ) {
        set(book.map { $0.title ?? "" }, for: Key.title)
        set(book.map { $0.author ?? "" }, for: Key.author)
        defaults.set(isPlaying, forKey: Key.isPlaying)
        defaults.set(currentTime, forKey: Key.currentTime)
        defaults.set(duration, forKey: Key.duration)
        defaults.set(now.timeIntervalSince1970, forKey: Key.updatedAt)
        defaults.set(playbackRate, forKey: Key.playbackRate)
        set(chapter?.title.flatMap { $0.isEmpty ? nil : $0 }, for: Key.chapterTitle)
        set(chapter?.start, for: Key.chapterStart)
        set(chapter?.end, for: Key.chapterEnd)
        set(chapter?.number, for: Key.chapterNumber)
        writeCoverIfChanged(cover, bookID: book?.id)
        defaults.removeObject(forKey: "np_coverImageData") // Written by older versions.
    }

    func read(now: Date = Date()) -> NowPlayingSnapshot {
        let isPlaying = defaults.bool(forKey: Key.isPlaying)
        let duration = defaults.double(forKey: Key.duration)
        let storedRate = defaults.float(forKey: Key.playbackRate)
        let rate = storedRate > 0 ? storedRate : 1
        let updatedAt = Date(timeIntervalSince1970: defaults.double(forKey: Key.updatedAt))
        let elapsed = isPlaying ? max(now.timeIntervalSince(updatedAt), 0) * Double(rate) : 0
        return NowPlayingSnapshot(
            title: defaults.string(forKey: Key.title),
            author: defaults.string(forKey: Key.author),
            isPlaying: isPlaying,
            current: min(max(defaults.double(forKey: Key.currentTime) + elapsed, 0), max(duration, 0)),
            duration: duration,
            cover: coverURL.flatMap { try? Data(contentsOf: $0, options: [.mappedIfSafe]) },
            playbackRate: rate,
            chapter: readChapter()
        )
    }

    private func readChapter() -> NowPlayingChapter? {
        // A missing number, start or end is not a chapter at 0.
        let keys = [Key.chapterNumber, Key.chapterStart, Key.chapterEnd]
        guard keys.allSatisfy({ defaults.object(forKey: $0) != nil }) else { return nil }
        return NowPlayingChapter(
            title: defaults.string(forKey: Key.chapterTitle),
            number: defaults.integer(forKey: Key.chapterNumber),
            start: defaults.double(forKey: Key.chapterStart),
            end: defaults.double(forKey: Key.chapterEnd)
        )
    }

    /// `write` runs every few seconds with the same cover. Reading the file back to compare
    /// bytes each time was wasted work, so it is touched only when the audiobook or the size of
    /// its cover changed.
    private func writeCoverIfChanged(_ cover: Data?, bookID: UUID?) {
        let stamp = bookID.map { "\($0.uuidString):\(cover?.count ?? 0)" }
        guard stamp != defaults.string(forKey: Key.coverStamp) else { return }
        set(stamp, for: Key.coverStamp)
        guard let coverURL else { return }
        if let cover {
            try? cover.write(to: coverURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: coverURL)
        }
    }

    // MARK: - Commands

    func leave(_ command: PlaybackCommand, now: Date = Date()) {
        defaults.set(command.rawValue, forKey: Key.command)
        defaults.set(now.timeIntervalSince1970, forKey: Key.commandDate)
    }

    func takeCommand(now: Date = Date()) -> PlaybackCommand? {
        guard let rawValue = defaults.string(forKey: Key.command) else { return nil }
        let age = now.timeIntervalSince1970 - defaults.double(forKey: Key.commandDate)
        defaults.removeObject(forKey: Key.command)
        defaults.removeObject(forKey: Key.commandDate)
        guard (0...Self.commandLifetime).contains(age) else { return nil }
        return PlaybackCommand(rawValue: rawValue)
    }

    private func set(_ value: Any?, for key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }
}

extension NowPlayingSnapshot {
    /// Before anything has been played.
    static let nothing = NowPlayingSnapshot(
        title: nil, author: nil, isPlaying: false, current: 0, duration: 0, cover: nil, playbackRate: 1, chapter: nil
    )
}
