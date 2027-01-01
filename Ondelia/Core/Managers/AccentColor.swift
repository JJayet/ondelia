import SwiftUI
import UIKit

/// The colour the listener picks for the whole app, in the order the choice shows them.
///
/// Raw values are stored and synced: the first six are those of the former accents, so a choice
/// made in an earlier version lands on its nearest new colour.
enum AccentColor: Int, CaseIterable, Sendable {
    case teal = 5
    case blue = 0
    case violet = 3
    case rose = 6
    case coral = 4
    case amber = 2
    case sage = 1
    case ivory = 7

    var displayName: String {
        switch self {
        case .teal: NSLocalizedString("Teal", comment: "Teal accent color")
        case .blue: NSLocalizedString("Blue", comment: "Blue accent color")
        case .violet: NSLocalizedString("Violet", comment: "Violet accent color")
        case .rose: NSLocalizedString("Rose", comment: "Rose accent color")
        case .coral: NSLocalizedString("Coral", comment: "Coral accent color")
        case .amber: NSLocalizedString("Amber", comment: "Amber accent color")
        case .sage: NSLocalizedString("Sage", comment: "Sage green accent color")
        case .ivory: NSLocalizedString("Ivory", comment: "Ivory accent color")
        }
    }

    /// Bright on dark, deep on light: readable as small text on both of its backgrounds.
    var color: Color { roles.accent }

    /// How the colour itself is shown where it is chosen, whatever the appearance.
    var swatch: Color { palette(dark: true).accent.color }

    /// The open book of the first launch, drawn in this colour.
    func bookArt(dark: Bool) -> String { dark ? "Onboarding/Book-\(name)" : "Onboarding/Book-\(name)-Light" }

    private var name: String {
        switch self {
        case .teal: "Teal"
        case .blue: "Blue"
        case .violet: "Violet"
        case .rose: "Rose"
        case .coral: "Coral"
        case .amber: "Amber"
        case .sage: "Sage"
        case .ivory: "Ivory"
        }
    }

    /// The palette as the screens use it.
    var roles: Roles { Self.allRoles[self] ?? Roles(of: self) }

    /// Made once. Two colours that answer to light and dark are never equal, however alike: made
    /// anew at each use, they had SwiftUI draw again everything that wore them.
    private static let allRoles = Dictionary(uniqueKeysWithValues: allCases.map { ($0, Roles(of: $0)) })

    /// The palette's colours, each answering to light and dark.
    struct Roles: Sendable {
        let accent: Color
        /// The accent as small text.
        let text: Color
        let onAccent: Color
        let background: Color
        let sheet: Color
        let ink: Color

        fileprivate init(of accent: AccentColor) {
            let (lightPalette, darkPalette) = (accent.palette(dark: false), accent.palette(dark: true))
            /// `increased` is how much closer to the ink it goes for whoever asks iOS for more contrast.
            func color(_ role: KeyPath<Palette, PaletteColor>, increased: Double = 0) -> Color {
                func shades(_ palette: Palette) -> (usual: UIColor, strong: UIColor) {
                    let color = palette[keyPath: role]
                    return (color.uiColor, color.mixed(with: palette.ink, by: increased).uiColor)
                }
                let (light, dark) = (shades(lightPalette), shades(darkPalette))
                return Color(uiColor: UIColor { traits in
                    let shades = traits.userInterfaceStyle == .dark ? dark : light
                    return traits.accessibilityContrast == .high ? shades.strong : shades.usual
                })
            }
            self.accent = color(\.accent, increased: 0.4)
            text = color(\.text, increased: 0.4)
            onAccent = color(\.onAccent)
            background = color(\.background)
            sheet = color(\.sheet)
            ink = color(\.ink)
        }
    }
}

/// One colour of a palette, as numbers: the sea of the first launch blends them.
struct PaletteColor: Equatable, Sendable {
    let rgb: SIMD3<Double>

    init(rgb: SIMD3<Double>) { self.rgb = rgb }

    init(_ hex: UInt32) {
        rgb = SIMD3(Double(hex >> 16 & 0xFF), Double(hex >> 8 & 0xFF), Double(hex & 0xFF)) / 255
    }

    var color: Color { Color(red: rgb.x, green: rgb.y, blue: rgb.z) }
    var uiColor: UIColor { UIColor(red: rgb.x, green: rgb.y, blue: rgb.z, alpha: 1) }

    func mixed(with other: Self, by fraction: Double) -> Self {
        Self(rgb: rgb + (other.rgb - rgb) * fraction)
    }
}

/// What an accent gives each part of the app, in one appearance.
struct Palette: Equatable, Sendable {
    let accent: PaletteColor
    /// Text and symbols on a button filled with the accent.
    let onAccent: PaletteColor
    let background: PaletteColor
    /// Raised over the background: bars.
    let bar: PaletteColor
    let sheet: PaletteColor
    let ink: PaletteColor
    let sky: PaletteColor
    let ring: PaletteColor
    /// The sea, from the horizon to the listener. The last one is the background.
    let sea: [PaletteColor]
    /// The accent as small text: a little closer to the ink, to be read on the colour of any cover.
    var text: PaletteColor { accent.mixed(with: ink, by: 0.28) }

    fileprivate init(
        dark accent: UInt32, on onAccent: UInt32, bar: UInt32, sheet: UInt32, sky: UInt32, ring: UInt32, sea: [UInt32]
    ) {
        self.init(
            accent: accent, onAccent: onAccent, bar: bar, sheet: sheet, ink: 0xFFFFFF, sky: sky, ring: ring, sea: sea
        )
    }

    fileprivate init(light accent: UInt32, bar: UInt32, ink: UInt32, sky: UInt32, ring: UInt32, sea: [UInt32]) {
        self.init(
            accent: accent, onAccent: 0xFFFFFF, bar: bar, sheet: bar, ink: ink, sky: sky, ring: ring, sea: sea
        )
    }

    private init(
        accent: UInt32, onAccent: UInt32, bar: UInt32, sheet: UInt32, ink: UInt32, sky: UInt32, ring: UInt32,
        sea: [UInt32]
    ) {
        self.accent = PaletteColor(accent)
        self.onAccent = PaletteColor(onAccent)
        self.bar = PaletteColor(bar)
        self.sheet = PaletteColor(sheet)
        self.ink = PaletteColor(ink)
        self.sky = PaletteColor(sky)
        self.ring = PaletteColor(ring)
        self.sea = sea.map(PaletteColor.init)
        background = PaletteColor(sea[sea.count - 1])
    }
}

extension AccentColor {
    func palette(dark: Bool) -> Palette { dark ? darkPalette : lightPalette }

    private var darkPalette: Palette {
        switch self {
        case .teal: Palette(
            dark: 0x5DE3EE, on: 0x002529, bar: 0x0B555A, sheet: 0x003337, sky: 0x004951, ring: 0x33969E,
            sea: [0x209199, 0x007881, 0x00636B, 0x005158, 0x003D43])
        case .blue: Palette(
            dark: 0x7DB4FF, on: 0x102034, bar: 0x324B6E, sheet: 0x182C46, sky: 0x1D3D69, ring: 0x6288BC,
            sea: [0x5A82B8, 0x436A9F, 0x325686, 0x264670, 0x1C3555])
        case .violet: Palette(
            dark: 0xB39DFF, on: 0x201B33, bar: 0x4C436B, sheet: 0x2D2644, sky: 0x3F3365, ring: 0x887CB8,
            sea: [0x8275B4, 0x6B5E9B, 0x584B82, 0x473C6D, 0x362D53])
        case .rose: Palette(
            dark: 0xFF9CCB, on: 0x2F1622, bar: 0x653B4F, sheet: 0x401F2F, sky: 0x5D2843, ring: 0xAF6F8D,
            sea: [0xAB6888, 0x925170, 0x7A3F5C, 0x65314B, 0x4D2539])
        case .coral: Palette(
            dark: 0xFF9480, on: 0x311612, bar: 0x6A3C34, sheet: 0x43201A, sky: 0x62291F, ring: 0xB67164,
            sea: [0xB26A5C, 0x985346, 0x804035, 0x6A3228, 0x51261E])
        case .amber: Palette(
            dark: 0xFFBD5C, on: 0x2C1C04, bar: 0x5F451D, sheet: 0x3B2706, sky: 0x573500, ring: 0xA67E45,
            sea: [0xA2773A, 0x89601F, 0x724D0C, 0x5E3D01, 0x482E03])
        case .sage: Palette(
            dark: 0x93DCA4, on: 0x0E2514, bar: 0x2E5438, sheet: 0x15331D, sky: 0x134925, ring: 0x5D956B,
            sea: [0x549063, 0x3D784D, 0x2B633B, 0x1F512E, 0x173D22])
        case .ivory: Palette(
            dark: 0xEADCBD, on: 0x231F16, bar: 0x514A3A, sheet: 0x302B1F, sky: 0x453C28, ring: 0x90856E,
            sea: [0x8A7F67, 0x726850, 0x5E543E, 0x4D4431, 0x3A3325])
        }
    }

    private var lightPalette: Palette {
        switch self {
        case .teal: Palette(
            light: 0x00747D, bar: 0xF3FCFD, ink: 0x00282B, sky: 0x90DBE2, ring: 0xE8FBFD,
            sea: [0x2EA2AB, 0x57B9C1, 0x85D0D6, 0xB3E3E8, 0xD8F3F5])
        case .blue: Palette(
            light: 0x39649E, bar: 0xF6FBFF, ink: 0x132237, sky: 0xADCFFD, ring: 0xEEF8FF,
            sea: [0x6893CD, 0x82AAE1, 0xA2C3F2, 0xC4DBFB, 0xE1EEFF])
        case .violet: Palette(
            light: 0x665699, bar: 0xFAF9FF, ink: 0x231D35, sky: 0xCDC4F9, ring: 0xF7F5FF,
            sea: [0x9385C8, 0xAA9DDD, 0xC2B8EE, 0xDAD4F8, 0xEDEAFF])
        case .rose: Palette(
            light: 0x8F486B, bar: 0xFFF7FB, ink: 0x321824, sky: 0xF3B9D3, ring: 0xFFF2F8,
            sea: [0xBF7799, 0xD490AF, 0xE7AEC7, 0xF4CCDD, 0xFDE6EF])
        case .coral: Palette(
            light: 0x964A3C, bar: 0xFFF8F6, ink: 0x341914, sky: 0xF9BBAE, ring: 0xFFF2EF,
            sea: [0xC6796A, 0xDB9284, 0xEDB0A3, 0xF8CEC5, 0xFFE7E1])
        case .amber: Palette(
            light: 0x865902, bar: 0xFEF9F3, ink: 0x2E1E06, sky: 0xEAC696, ring: 0xFFF5E8,
            sea: [0xB58746, 0xCA9F64, 0xDEBA8B, 0xEDD5B5, 0xF8EBD9])
        case .sage: Palette(
            light: 0x2F7344, bar: 0xF6FCF7, ink: 0x102816, sky: 0xAADAB4, ring: 0xEEFBF0,
            sea: [0x62A272, 0x7DB88B, 0x9FCFA9, 0xC3E3C9, 0xE0F2E4])
        case .ivory: Palette(
            light: 0x6E6248, bar: 0xFBFAF7, ink: 0x252118, sky: 0xD5CBB7, ring: 0xF9F6F1,
            sea: [0x9B9075, 0xB2A78E, 0xC9C0AC, 0xDFD9CB, 0xF0ECE5])
        }
    }
}
