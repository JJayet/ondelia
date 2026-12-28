import SwiftUI

/// The button a card or a sheet is about, as wide as the room it has; `quiet` for the one beside it.
struct CapsuleButtonStyle: ButtonStyle {
    /// `contrast` is black on a light page and white on a dark one.
    enum Kind { case prominent, quiet, contrast }

    var kind = Kind.prominent
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    private var ink: AnyShapeStyle {
        switch kind {
        case .prominent: AnyShapeStyle(Color.onAccent)
        case .quiet: AnyShapeStyle(.primary)
        case .contrast: AnyShapeStyle(colorScheme == .dark ? Color.black : Color.white)
        }
    }

    private var fill: AnyShapeStyle {
        switch kind {
        case .prominent: AnyShapeStyle(.tint)
        case .quiet: AnyShapeStyle(.primary.opacity(0.1))
        case .contrast: AnyShapeStyle(colorScheme == .dark ? Color.white : Color.black)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(height < 50 ? 15.5 : 16.5, weight: kind == .quiet ? .semibold : .bold)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
            .opacity(!isEnabled ? 0.5 : configuration.isPressed ? 0.75 : 1)
    }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
    static func capsule(_ kind: CapsuleButtonStyle.Kind = .prominent, height: CGFloat = 54) -> CapsuleButtonStyle {
        CapsuleButtonStyle(kind: kind, height: height)
    }
}
