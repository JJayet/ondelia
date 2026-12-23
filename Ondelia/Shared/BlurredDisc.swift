import SwiftUI

/// A disc of colour, blurred, as `Circle().fill(color).blur(radius:)` draws it.
///
/// A blur this wide is worked out again for each frame in which anything over it moves, and the
/// backdrop has two under every screen. What it looks like is known beforehand: a gradient of the
/// same strength at each distance from the centre costs next to nothing.
struct BlurredDisc: View {
    let color: Color
    let diameter: CGFloat
    let blur: CGFloat

    private static let steps = 16

    var body: some View {
        let radius = diameter / 2
        // Past three times the blur there is nothing left to see.
        let reach = radius + 3 * blur
        RadialGradient(
            stops: (0...Self.steps).map { step in
                let share = CGFloat(step) / CGFloat(Self.steps)
                let strength = step == Self.steps ? 0 : Self.strength(at: share * reach, radius: radius, blur: blur)
                return Gradient.Stop(color: color.opacity(strength), location: share)
            },
            center: .center,
            startRadius: 0,
            endRadius: reach
        )
        .frame(width: reach * 2, height: reach * 2)
        .padding(-3 * blur)
    }

    /// How much of the colour is left at `distance` from the centre, from 0 to 1.
    ///
    /// A blur spreads each point as a bell curve as wide as `blur`. Down each vertical line of the
    /// disc that adds up to an error function; the lines are then added up one by one.
    static func strength(at distance: CGFloat, radius: CGFloat, blur: CGFloat) -> Double {
        guard radius > 0, blur > 0 else { return 0 }
        let distance = Double(distance / blur), radius = Double(radius / blur)
        let lines = 48
        let width = 2 * radius / Double(lines)
        let sum = (0..<lines).reduce(0.0) { sum, line in
            let x = -radius + (Double(line) + 0.5) * width
            let halfHeight = (radius * radius - x * x).squareRoot()
            let offset = x - distance
            return sum + exp(-offset * offset / 2) * erf(halfHeight / 2.0.squareRoot())
        }
        return min(sum * width / (2 * Double.pi).squareRoot(), 1)
    }
}
