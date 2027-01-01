import SwiftUI

extension View {
    /// The system font at a size from the design, growing with the listener's text size. For
    /// text; a symbol in a tile of fixed size keeps `.font(.system(size:))`.
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }

    /// A symbol beside text grows with it, but not to twice its size: it would take the room of the words.
    func scaledSymbol(_ size: CGFloat, weight: Font.Weight = .regular) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: .default, limit: size * 1.8))
    }

    /// A page that stays still scrolls at the accessibility sizes, where it may be taller than the screen.
    func scrollsWhenLarge() -> some View { modifier(ScrollsWhenLarge()) }
}

private struct ScrollsWhenLarge: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            GeometryReader { geometry in
                ScrollView { content.frame(minHeight: geometry.size.height) }
                    .scrollBounceBehavior(.basedOnSize)
            }
        } else {
            content
        }
    }
}

private struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design
    private let limit: CGFloat

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, limit: CGFloat = .infinity) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: Self.style(for: size))
        self.weight = weight
        self.design = design
        self.limit = limit
    }

    func body(content: Content) -> some View {
        content.font(.system(size: min(size, limit), weight: weight, design: design))
    }

    /// The text style drawn at about this size, whose growth the text then follows.
    private static func style(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<12: .caption2
        case ..<13: .caption
        case ..<14: .footnote
        case ..<16: .subheadline
        case ..<18: .body
        case ..<22: .title3
        case ..<28: .title2
        case ..<34: .title
        default: .largeTitle
        }
    }
}
