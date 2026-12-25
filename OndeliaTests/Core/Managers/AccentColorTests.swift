import Foundation
import Testing
import UIKit
@testable import Isora

@MainActor
struct AccentColorTests {
    /// Defaults of their own, thrown away after.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "AccentColorTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    @Test("Someone who never chose keeps the blue they know")
    func keepsBlue() throws {
        try withDefaults { defaults in
            defaults.set(true, forKey: OnboardingView.completedKey)
            ThemeManager.keepFormerDefaultAccent(in: defaults)
            #expect(defaults.object(forKey: "accentColor") as? Int == AccentColor.blue.rawValue)
        }
    }

    @Test("A new listener is left to the new default, even after the welcome screens")
    func newListener() throws {
        try withDefaults { defaults in
            ThemeManager.keepFormerDefaultAccent(in: defaults)
            defaults.set(true, forKey: OnboardingView.completedKey)
            ThemeManager.keepFormerDefaultAccent(in: defaults)
            #expect(defaults.object(forKey: "accentColor") == nil)
        }
    }

    @Test("A choice already made is left alone")
    func keepsChoice() throws {
        try withDefaults { defaults in
            defaults.set(true, forKey: OnboardingView.completedKey)
            defaults.set(AccentColor.violet.rawValue, forKey: "accentColor")
            ThemeManager.keepFormerDefaultAccent(in: defaults)
            #expect(defaults.integer(forKey: "accentColor") == AccentColor.violet.rawValue)
        }
    }

    @Test("Text can be read on every colour, in light and in dark", arguments: AccentColor.allCases)
    func contrast(accent: AccentColor) {
        for dark in [true, false] {
            let palette = accent.palette(dark: dark)
            #expect(palette.sea.count == 5)
            #expect(contrast(palette.onAccent, palette.accent) >= 4.5)
            #expect(contrast(palette.accent, palette.background) >= 4.5)
            #expect(contrast(palette.accent, palette.sheet) >= 4.5)
            #expect(contrast(palette.ink, palette.background) >= 7)
        }
    }

    @Test("Each colour has its book, in light and in dark", arguments: AccentColor.allCases)
    func bookArt(accent: AccentColor) {
        #expect(UIImage(named: accent.bookArt(dark: true)) != nil)
        #expect(UIImage(named: accent.bookArt(dark: false)) != nil)
    }

    @Test("A color is the same one each time, so that SwiftUI has nothing to draw again", arguments: AccentColor.allCases)
    func sameColorEachTime(accent: AccentColor) {
        #expect(accent.color == accent.color)
        #expect(accent.roles.background == accent.roles.background)
        #expect(accent.roles.ink == accent.roles.ink)
    }

    @Test("Each icon can be shown, and iOS knows the ones to change to", arguments: AppIcon.allCases)
    func icon(icon: AppIcon) throws {
        #expect(UIImage(named: icon.preview) != nil)
        guard let name = icon.alternateName else { return }
        let icons = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
        let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        #expect(alternates[name] != nil)
    }

    private func contrast(_ one: PaletteColor, _ other: PaletteColor) -> Double {
        let (first, second) = (luminance(one), luminance(other))
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    private func luminance(_ color: PaletteColor) -> Double {
        func linear(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.rgb.x) + 0.7152 * linear(color.rgb.y) + 0.0722 * linear(color.rgb.z)
    }
}
