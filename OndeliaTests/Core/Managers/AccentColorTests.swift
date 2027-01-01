import Foundation
import SwiftUI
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
            for ground in Self.covers(dark: dark) { #expect(contrast(palette.text, ground) >= 4.5) }
        }
    }

    @Test("Quiet text can be read on the colour of any cover, and more so when iOS is asked for contrast", arguments: [true, false])
    func quietText(dark: Bool) {
        func color(_ contrast: UIAccessibilityContrast) -> UIColor {
            UIColor(Color.quietText).resolvedColor(with: UITraitCollection { traits in
                traits.userInterfaceStyle = dark ? .dark : .light
                traits.accessibilityContrast = contrast
            })
        }
        let (usual, strong) = (color(.normal), color(.high))
        for ground in Self.covers(dark: dark) {
            let usualContrast = contrast(blend(usual, over: ground), ground)
            #expect(usualContrast >= 4.5)
            #expect(contrast(blend(strong, over: ground), ground) > usualContrast)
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
        #expect(accent.roles.text == accent.roles.text)
    }

    @Test("Each icon can be shown, and iOS knows the ones to change to", arguments: AppIcon.allCases)
    func icon(icon: AppIcon) throws {
        #expect(UIImage(named: icon.preview) != nil)
        guard let name = icon.alternateName else { return }
        let icons = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
        let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        #expect(alternates[name] != nil)
    }

    /// What is behind the text about a book, whatever its cover.
    private static func covers(dark: Bool) -> [PaletteColor] {
        stride(from: CGFloat.zero, to: 1, by: 1 / 24).flatMap { hue in
            [CGFloat.zero, 0.3, 0.6, 1].flatMap { CoverBackground.ends(hue: hue, saturation: $0, dark: dark) }
        }
        .map { PaletteColor(rgb: channels($0).rgb) }
    }

    private static func channels(_ color: UIColor) -> (rgb: SIMD3<Double>, alpha: Double) {
        var (red, green, blue, alpha) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (SIMD3(Double(red), Double(green), Double(blue)), Double(alpha))
    }

    private func blend(_ color: UIColor, over ground: PaletteColor) -> PaletteColor {
        let (rgb, alpha) = Self.channels(color)
        return ground.mixed(with: PaletteColor(rgb: rgb), by: alpha)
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
