import os

/// App-wide loggers, one per area so Console and `log stream` can filter by category.
///
/// Prefer these over `print`: unified logging keeps release builds quiet, is cheap when nobody
/// is listening, and redacts interpolated values by default — book titles and file paths are
/// user data and must not land in a sysdiagnose. Mark a value `privacy: .public` only when it
/// carries no user data (a count, a duration, an enum case).
enum Log {
    private static let subsystem = "io.jayet.Isora"

    /// Playback engines, audio session, remote commands, now-playing.
    static let audio = Logger(subsystem: subsystem, category: "audio")
    /// Picking, copying, unzipping and parsing incoming books.
    static let library = Logger(subsystem: subsystem, category: "library")
    /// SwiftData container lifecycle and backups.
    static let store = Logger(subsystem: subsystem, category: "store")
    /// Speech recognition.
    static let transcription = Logger(subsystem: subsystem, category: "transcription")
    /// Views and view models.
    static let ui = Logger(subsystem: subsystem, category: "ui")
    /// Hardcover matching and shelf sync.
    static let hardcover = Logger(subsystem: subsystem, category: "hardcover")
    /// The listener's ChatGPT: signing in, and what it answers with. Never what was said.
    static let chatGPT = Logger(subsystem: subsystem, category: "chatgpt")
    /// What is looked up around an audiobook on Wikipedia. Never which one.
    static let tidbits = Logger(subsystem: subsystem, category: "tidbits")
    /// Apple Watch connectivity: snapshots, events, chapter export and transfers.
    static let sync = Logger(subsystem: subsystem, category: "sync")

    /// The waits a listener notices — opening the library, an audiobook, an import — as
    /// intervals in Instruments, under Points of Interest.
    static let signposter = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)
}
