import SwiftUI

extension View {
    /// Keeps to `lines`, except at the accessibility sizes: a line holds a word or two there, so it takes what it needs.
    func wrapsWhenLarge(_ lines: Int = 1) -> some View { modifier(LargeTextLines(lines: lines)) }
}

private struct LargeTextLines: ViewModifier {
    let lines: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : lines)
    }
}
