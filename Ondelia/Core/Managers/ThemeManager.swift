import SwiftUI

@MainActor
@Observable
final class ThemeManager {    
    static let shared = ThemeManager()
    
    var currentTheme: AppTheme = .system
    var accentColor = AccentColor.teal
    var bookBackground = BookBackground.cover
    /// Separate, so a listener can step back 10 s to re-hear a sentence and forward 30 s past
    /// a recap. Both keys fall back to the old shared "skipInterval" so existing users keep
    /// the interval they chose.
    var skipBackInterval: SkipInterval = .fifteen
    var skipForwardInterval: SkipInterval = .fifteen
    /// When on, every book plays at `globalSpeed` instead of its own remembered speed.
    var globalSpeedEnabled: Bool = false
    var globalSpeed: Float = 1.0
    /// When on, resuming rewinds a little — more after a long pause. See `+SmartRewind`.
    var smartRewindEnabled: Bool = true
    
    private init() {
        // Load settings without GCD to align with @MainActor
        Task { self.loadSettings() }
    }
    
    /// Also re-run when iCloud brings new values: the properties above are cached copies.
    func loadSettings() {
        // `integer(forKey:)`, not `object as? Int`: a launch argument such as `-selectedTheme 2`
        // (the dark screenshots) lands in the defaults as a string.
        let theme = Self.storedInt("selectedTheme").flatMap(AppTheme.init) ?? .system
        Self.keepFormerDefaultAccent()
        let accent = Self.storedInt("accentColor").flatMap(AccentColor.init) ?? .teal
        let bookBackground = UserDefaults.standard.string(forKey: BookBackground.key).flatMap(BookBackground.init)

        let storedGlobalSpeed = UserDefaults.standard.object(forKey: "globalSpeed") as? Double
        // `bool(forKey:)` reads an absent key as false, which would ship the feature off.
        let storedSmartRewind = UserDefaults.standard.object(forKey: "smartRewindEnabled") as? Bool

        // Update published properties on main actor
        self.globalSpeedEnabled = UserDefaults.standard.bool(forKey: "globalSpeedEnabled")
        self.globalSpeed = storedGlobalSpeed.map(Float.init) ?? 1.0
        self.smartRewindEnabled = storedSmartRewind ?? true
        self.currentTheme = theme
        self.accentColor = accent
        self.bookBackground = bookBackground ?? .cover
        self.skipBackInterval = Self.loadSkipInterval(key: "skipBackInterval")
        self.skipForwardInterval = Self.loadSkipInterval(key: "skipForwardInterval")

        // Remote commands are registered before this runs, with the default interval.
        GlobalAudioManager.shared.applyRemoteSkipInterval()
    }
    
    func setTheme(_ theme: AppTheme) {
        currentTheme = theme
        UserDefaults.standard.set(theme.rawValue, forKey: "selectedTheme")
    }
    
    func setAccentColor(_ color: AccentColor) {
        accentColor = color
        UserDefaults.standard.set(color.rawValue, forKey: "accentColor")
    }
    
    func setBookBackground(_ background: BookBackground) {
        bookBackground = background
        UserDefaults.standard.set(background.rawValue, forKey: BookBackground.key)
    }

    /// Blue was the default before 2.0 and was never written down. Someone who already uses the
    /// app keeps it; a new listener starts with teal. Decided once, on the first launch of 2.0.
    static func keepFormerDefaultAccent(in defaults: UserDefaults = .standard) {
        let decided = "accentColor.formerDefaultKept"
        guard !defaults.bool(forKey: decided) else { return }
        defaults.set(true, forKey: decided)
        guard defaults.object(forKey: "accentColor") == nil, defaults.bool(forKey: OnboardingView.completedKey)
        else { return }
        defaults.set(AccentColor.blue.rawValue, forKey: "accentColor")
    }

    /// The stored integer, or nil when the key is absent (`integer(forKey:)` alone says 0).
    private static func storedInt(_ key: String) -> Int? {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: key) == nil ? nil : defaults.integer(forKey: key)
    }

    private static func loadSkipInterval(key: String) -> SkipInterval {
        let raw = storedInt(key) ?? storedInt("skipInterval")
        return raw.flatMap(SkipInterval.init) ?? .fifteen
    }

    func setSkipBackInterval(_ interval: SkipInterval) {
        skipBackInterval = interval
        UserDefaults.standard.set(interval.rawValue, forKey: "skipBackInterval")
        skipIntervalsDidChange()
    }

    func setSkipForwardInterval(_ interval: SkipInterval) {
        skipForwardInterval = interval
        UserDefaults.standard.set(interval.rawValue, forKey: "skipForwardInterval")
        skipIntervalsDidChange()
    }

    /// The lock screen glyphs and the watch both show the interval, so both follow the setting.
    private func skipIntervalsDidChange() {
        GlobalAudioManager.shared.applyRemoteSkipInterval()
        WatchSyncService.shared.pushSnapshot()
    }

    func setGlobalSpeedEnabled(_ enabled: Bool) {
        globalSpeedEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "globalSpeedEnabled")
    }

    func setGlobalSpeed(_ speed: Float) {
        globalSpeed = speed
        UserDefaults.standard.set(Double(speed), forKey: "globalSpeed")
    }

    func setSmartRewindEnabled(_ enabled: Bool) {
        smartRewindEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "smartRewindEnabled")
    }
}
