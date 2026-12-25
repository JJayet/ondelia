import SwiftUI

/// The button a card or a sheet is about, as wide as the room it has; `quiet` for the one beside it.
struct CapsuleButtonStyle: ButtonStyle {
    enum Kind { case prominent, quiet }

    var kind = Kind.prominent
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(height < 50 ? 15.5 : 16.5, weight: kind == .prominent ? .bold : .semibold)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(kind == .prominent ? AnyShapeStyle(Color.onAccent) : AnyShapeStyle(.primary))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(kind == .prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.1)), in: Capsule())
            .contentShape(Capsule())
            .opacity(!isEnabled ? 0.5 : configuration.isPressed ? 0.75 : 1)
    }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
    static func capsule(_ kind: CapsuleButtonStyle.Kind = .prominent, height: CGFloat = 54) -> CapsuleButtonStyle {
        CapsuleButtonStyle(kind: kind, height: height)
    }
}
