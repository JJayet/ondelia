import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

public enum PlaybackCommand: String, Codable, Sendable {
    case toggle
    case skipForward
    case skipBackward
}

/// Where the apps leave what is playing for their widgets, and the widgets their commands.
///
/// It owns no state of its own: everything lives in the shared UserDefaults suite and one file
/// in the app group container.
public enum NowPlayingSharedStore {
    public static let appGroupID = "group.io.jayet.isora"
    public static let commandNotificationName = "group.io.jayet.isora.playback-command"
    /// The Control Center toggle, which shows the same state as the widgets.
    public static let controlKind = "io.jayet.Isora.playback-control"

    /// Each platform has exactly one now-playing widget, and they do not share a kind.
    private static var widgetKind: String {
        #if os(watchOS)
        "IsoraWatchNowPlaying"
        #else
        "NowPlayingWidget"
        #endif
    }

    private static var shared: NowPlayingFiles? {
        UserDefaults(suiteName: appGroupID).map { defaults in
            NowPlayingFiles(defaults: defaults, coverURL: coverURL)
        }
    }

    private static var coverURL: URL? {
        #if canImport(Darwin)
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appending(path: "now-playing-cover.jpg")
        #else
        nil
        #endif
    }

    // MARK: - What is playing

    /// `chapter` is what the watch complication draws; nil makes it fall back to the whole
    /// audiobook. A `book` of nil says nothing is playing.
    public static func write(
        book: NowPlayingBook?,
        isPlaying: Bool,
        currentTime: TimeInterval,
        duration: TimeInterval,
        cover: Data?,
        playbackRate: Float = 1,
        chapter: NowPlayingChapter? = nil,
        reloadsTimeline: Bool = true
    ) {
        guard let shared else { return }
        shared.write(
            book: book, isPlaying: isPlaying, currentTime: currentTime, duration: duration,
            cover: cover, playbackRate: playbackRate, chapter: chapter
        )
        #if canImport(WidgetKit)
        guard reloadsTimeline else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        #if os(iOS)
        ControlCenter.shared.reloadControls(ofKind: controlKind)
        #endif
        #endif
    }

    public static func read() -> NowPlayingSnapshot {
        shared?.read() ?? .nothing
    }

    // MARK: - Commands

    /// Leaves a command for the app and wakes it, if it is running.
    public static func send(_ command: PlaybackCommand) {
        guard let shared else { return }
        shared.leave(command)
        #if canImport(Darwin)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(commandNotificationName as CFString),
            nil,
            nil,
            true
        )
        #endif
    }

    /// The command left by a widget, once, unless it is too old to still be wanted.
    public static func consumePlaybackCommand() -> PlaybackCommand? {
        shared?.takeCommand()
    }
}
