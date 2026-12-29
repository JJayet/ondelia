import SwiftUI

/// The springs the screens share, named after what they move.
enum Motion {
    /// The parts of a page as they come up, one after another.
    static let rise = Animation.spring(response: 0.62, dampingFraction: 0.9)
    /// A view that changes place or size.
    static let view = Animation.spring(response: 0.44, dampingFraction: 0.82)
}

extension View {
    /// Each time `trigger` changes, starts over from there and springs back into place.
    func nudges(
        from offset: CGSize = .zero, scale: CGFloat = 1, angle: Double = 0, fades: Bool = false,
        spring: Spring = Spring(response: 0.44, dampingRatio: 0.82), trigger: some Equatable & SendableMetatype
    ) -> some View {
        modifier(Nudge(offset: offset, scale: scale, angle: angle, fades: fades, spring: spring, trigger: trigger))
    }
}

/// The bar of tabs coming up from under the screen in `AppOpening`. SwiftUI moves what is in a tab, not the bar.
struct TabBarOpening: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Probe() }
    func updateUIView(_ view: UIView, context: Context) {}

    private final class Probe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, AppOpening.isUnderway, !UIAccessibility.isReduceMotionEnabled,
                  traitCollection.horizontalSizeClass == .compact else { return }
            var responder: UIResponder? = self
            while let next = responder?.next, !(responder is UITabBarController) { responder = next }
            guard let bar = (responder as? UITabBarController)?.tabBar else { return }
            // With the Library: the controller lays the bar out again meanwhile.
            let hold = CABasicAnimation(keyPath: "transform.translation.y")
            (hold.fromValue, hold.toValue, hold.duration) = (110, 110, 2)
            bar.layer.add(hold, forKey: "hold")
            Task {
                await AppOpening.built()
                bar.layer.add(.rise(by: 110, in: AppOpening.duration), after: 0.06, forKey: "opening")
                bar.layer.removeAnimation(forKey: "hold")
            }
        }
    }
}

private struct Nudge<Trigger: Equatable & SendableMetatype>: ViewModifier {
    private struct Pose {
        /// 1 where it starts from, 0 in place.
        var away = 0.0
        var opacity = 1.0
    }

    let offset: CGSize
    let scale: CGFloat
    let angle: Double
    let fades: Bool
    let spring: Spring
    let trigger: Trigger
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: Pose(), trigger: trigger) { content, pose in
                content
                    .rotationEffect(.degrees(angle * pose.away))
                    .scaleEffect(1 + (scale - 1) * pose.away)
                    .offset(x: offset.width * pose.away, y: offset.height * pose.away)
                    .opacity(pose.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.away) {
                    MoveKeyframe(1)
                    SpringKeyframe(0, duration: 0.7, spring: spring)
                }
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(fades ? 0 : 1)
                    LinearKeyframe(1, duration: 0.18)
                }
            }
        }
    }
}
