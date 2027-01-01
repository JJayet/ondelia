import SwiftUI

extension EnvironmentValues {
    /// The listener's own text size, inside what holds it down. See `holdsTextSize(at:)`.
    @Entry var ownTextSize: DynamicTypeSize?
}

extension View {
    /// For what never scrolls and has no room for the largest text. What scrolls inside it, or opens from it, gets
    /// the listener's own size back with `takesOwnTextSize()`.
    func holdsTextSize(at limit: DynamicTypeSize = .xxxLarge) -> some View { modifier(HeldTextSize(limit: limit)) }

    func takesOwnTextSize() -> some View { modifier(OwnTextSize()) }
}

private struct HeldTextSize: ViewModifier {
    let limit: DynamicTypeSize
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.ownTextSize) private var own

    func body(content: Content) -> some View {
        content
            .dynamicTypeSize(...limit)
            .environment(\.ownTextSize, own ?? size)
    }
}

private struct OwnTextSize: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.ownTextSize) private var own

    func body(content: Content) -> some View {
        content
            .dynamicTypeSize(own ?? size)
            .environment(\.ownTextSize, nil)
    }
}
