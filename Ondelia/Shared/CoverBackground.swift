import LibraryModels
import SwiftUI

/// The calm canvas of the player, an audiobook's page and the Library: the cover's hue at a set
/// strength, a little deeper towards the bottom. The cover's own brightness is left out: a dark
/// one made a black screen, a grey one a muddy one. No blur, so it costs nothing to scroll over.
struct CoverBackground: View {
    let audiobook: AudiobookModel?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }

    private var colors: [Color] {
        var (hue, saturation) = (CGFloat.zero, CGFloat.zero)
        UIColor(CoverTintCache.tint(for: audiobook).primary)
            .getHue(&hue, saturation: &saturation, brightness: nil, alpha: nil)
        return colorScheme == .dark
            ? [
                Color(hue: hue, saturation: min(saturation, 0.5), brightness: 0.27),
                Color(hue: hue, saturation: min(saturation, 0.5), brightness: 0.16)
            ]
            : [
                Color(hue: hue, saturation: min(saturation * 0.08, 0.04), brightness: 1),
                Color(hue: hue, saturation: min(saturation * 0.2, 0.1), brightness: 0.97)
            ]
    }
}

extension Color {
    /// A card or a chosen segment on `CoverBackground`: lighter than it in both appearances. A
    /// darker one read as grey on grey in light mode.
    static let calmFill = Color(uiColor: UIColor { traits in
        UIColor(white: 1, alpha: traits.userInterfaceStyle == .dark ? 0.12 : 0.72)
    })
}

/// The accent as small text: deepened in light mode, where the pale accents could not be read.
struct AccentText: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View { content.foregroundStyle(Self.color(in: colorScheme)) }

    static func color(in colorScheme: ColorScheme) -> Color {
        let accent = ThemeManager.shared.accentColor.color
        return colorScheme == .dark ? accent : accent.mix(with: .black, by: 0.35)
    }
}

extension View {
    func accentText() -> some View { modifier(AccentText()) }
}
