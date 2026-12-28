import SwiftUI

/// The Librarian's mark: a lit sphere in the listener's colour that breathes, faster while it thinks.
struct LibrarianOrb: View {
    enum Breath { case none, calm, thinking }

    var size: CGFloat = 30
    var breath = Breath.none
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            glow
            Self.sphere(size)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Its sphere alone, for the sidebar: a tab draws an image and nothing else.
    @MainActor static func icon(side: CGFloat = 20) -> UIImage? {
        let renderer = ImageRenderer(content: sphere(side).frame(width: side, height: side))
        renderer.scale = 3
        return renderer.uiImage?.withRenderingMode(.alwaysOriginal)
    }

    /// With room for its light, which a picture of it would cut.
    static func flying(_ size: CGFloat) -> some View { LibrarianOrb(size: size).padding(size) }

    private static func sphere(_ size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(
                colors: [.white, .chosenAccent, Color(red: 0.56, green: 0.42, blue: 1)],
                center: UnitPoint(x: 0.34, y: 0.3), startRadius: 0, endRadius: size * 0.9
            ))
    }

    @ViewBuilder
    private var glow: some View {
        let halo = Circle().fill(Color.chosenAccent).padding(-size * 0.16).blur(radius: size * 0.24)
        if breath == .none || reduceMotion {
            halo.opacity(0.6)
        } else {
            halo.phaseAnimator([false, true]) { halo, isFull in
                halo.opacity(isFull ? 0.85 : 0.5).scaleEffect(isFull ? 1.06 : 1)
            } animation: { _ in
                .easeInOut(duration: breath == .thinking ? 0.7 : 2.25)
            }
        }
    }
}
