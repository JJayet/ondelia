import LibraryModels
import SwiftUI

/// The listener's colour, flat, behind every screen that is not about one book.
struct PageBackground: View {
    var body: some View {
        Color.page
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// Behind the player, an audiobook's page and a collection's: the cover's colour or the
/// listener's, as they chose in Settings.
struct BookBackdrop: View {
    let audiobook: AudiobookModel?

    var body: some View {
        switch ThemeManager.shared.bookBackground {
        case .cover: CoverBackground(audiobook: audiobook)
        case .accent: PageBackground()
        }
    }
}

/// The calm canvas of a book: the cover's hue at a set strength, a little deeper towards the
/// bottom. The cover's own brightness is left out: a dark one made a black screen, a grey one a
/// muddy one. No blur, so it costs nothing to scroll over.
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
                Color(hue: hue, saturation: min(saturation, 0.62), brightness: 0.31),
                Color(hue: hue, saturation: min(saturation, 0.62), brightness: 0.2)
            ]
            : [
                Color(hue: hue, saturation: min(saturation * 0.2, 0.12), brightness: 0.97),
                Color(hue: hue, saturation: min(saturation * 0.26, 0.16), brightness: 0.94)
            ]
    }
}

extension Color {
    /// A card or a chosen segment on any of these backgrounds: lighter than it in both
    /// appearances. A darker one read as grey on grey in light mode.
    static let calmFill = Color(uiColor: UIColor { traits in
        UIColor(white: 1, alpha: traits.userInterfaceStyle == .dark ? 0.1 : 0.68)
    })

    /// What a row of segments or a round button sits in: a little apart from the background.
    static let quietFill = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.14) : UIColor(white: 0, alpha: 0.07)
    })

    /// The listener's colour. `Color.accentColor` reads the asset catalogue, not the choice.
    @MainActor static var chosenAccent: Color { ThemeManager.shared.accentColor.color }
    /// Text and symbols on a button filled with it.
    @MainActor static var onAccent: Color { ThemeManager.shared.accentColor.dynamic(\.onAccent) }
    /// Its background, flat.
    @MainActor static var page: Color { ThemeManager.shared.accentColor.dynamic(\.background) }
    /// Text over the sea of the first launch: white, or the colour at its deepest.
    @MainActor static var ink: Color { ThemeManager.shared.accentColor.dynamic(\.ink) }
    /// The ground of the sheets that open over that background.
    @MainActor static var sheet: Color { ThemeManager.shared.accentColor.dynamic(\.sheet) }
}

/// The accent as small text. Its light-mode colour is deep enough to read.
struct AccentText: ViewModifier {
    func body(content: Content) -> some View { content.foregroundStyle(Color.chosenAccent) }
}

extension View {
    func accentText() -> some View { modifier(AccentText()) }

    /// The rows of a grouped list on that background, which the system draws opaque.
    func cardRows() -> some View { listRowBackground(Color.calmFill) }

    /// A scrolling screen on the listener's colour rather than the system's grey.
    func onPageBackground() -> some View {
        scrollContentBackground(.hidden).background(PageBackground())
    }
}
