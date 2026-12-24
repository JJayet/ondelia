import Foundation

/// What the next and previous buttons of a car, headphones or a steering wheel do. Bluetooth has
/// no command for a number of seconds: next and previous are all these can send.
enum TrackButtons: String, CaseIterable, Sendable {
    /// They skip by the intervals from Settings, like the app's own buttons.
    case seconds
    /// They change chapter.
    case chapter

    /// Settings key. Synced: the choice belongs to the listener, not the device.
    static let key = "playback.trackButtons"
    static let fallback = TrackButtons.seconds

    static var current: TrackButtons {
        UserDefaults.standard.string(forKey: key).flatMap(TrackButtons.init) ?? fallback
    }
}
