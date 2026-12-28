import UIKit

/// Takes the player to or from the mini player, by itself or under a finger.
@MainActor
final class PlayerTransition: NSObject {
    private static let duration = 0.5

    private let end: PlayerFlight.End
    private let morph: PlayerMorph
    private let onEnd: () -> Void

    private var context: (any UIViewControllerContextTransitioning)?
    private var flight: PlayerFlight?
    private var animator: UIViewPropertyAnimator?
    /// How far the finger has pulled, and its speed once it let go: it may do both before UIKit
    /// has the transition ready.
    private var pulled: CGFloat = 0
    private var released: CGFloat?

    init(to end: PlayerFlight.End, with morph: PlayerMorph, onEnd: @escaping () -> Void = {}) {
        self.end = end
        self.morph = morph
        self.onEnd = onEnd
    }

    /// Let go of `progress` of the way down, at `velocity` points a second: down, or back up?
    nonisolated static func closes(progress: CGFloat, velocity: CGFloat) -> Bool {
        if abs(velocity) > 300 { return velocity > 0 }
        return progress > 0.35
    }

    func pull(by distance: CGFloat) {
        pulled = distance
        guard let animator, let flight else { return }
        animator.fractionComplete = min(max(distance / flight.travel, 0), 0.99)
        context?.updateInteractiveTransition(animator.fractionComplete)
    }

    func release(velocity: CGFloat) {
        guard let animator, let flight else {
            released = velocity
            return
        }
        let progress = animator.fractionComplete
        var speed: CGFloat = 0
        if Self.closes(progress: progress, velocity: velocity) {
            context?.finishInteractiveTransition()
            // In lengths of what is left to go.
            speed = min(max(velocity, 0) / ((1 - progress) * flight.travel), 12)
        } else {
            context?.cancelInteractiveTransition()
            morph.showControls()
            animator.isReversed = true
        }
        let spring = UISpringTimingParameters(dampingRatio: 0.9, initialVelocity: CGVector(dx: speed, dy: speed))
        animator.continueAnimation(withTimingParameters: spring, durationFactor: 1)
    }

    /// Both screens in place and the flight ready to leave. Nil without a player to move.
    private func prepare(_ context: any UIViewControllerContextTransitioning) -> UIViewPropertyAnimator? {
        self.context = context
        FrameRate.shared.raise()
        let container = context.containerView
        guard let screen = context.viewController(forKey: end == .player ? .to : .from), let player = screen.view else {
            context.completeTransition(true)
            onEnd()
            return nil
        }
        if end == .player {
            // Before it is first drawn: its cover is on its way.
            morph.takeOff()
            player.frame = context.finalFrame(for: screen)
            container.addSubview(player)
        } else if let tabs = context.view(forKey: .to) {
            tabs.frame = container.bounds
            container.insertSubview(tabs, at: 0)
        }
        container.layoutIfNeeded()

        let flight = PlayerFlight(of: player, in: container, with: morph)
        if flight.flies { morph.takeOff() } else { morph.land() }
        let animator = flight.animator(to: end, duration: Self.duration)
        animator.addCompletion { [self] position in arrive(position == .end) }
        self.flight = flight
        self.animator = animator
        return animator
    }

    private func arrive(_ completed: Bool) {
        morph.land()
        Task {
            // The real cover is drawn again before its copy goes.
            try? await Task.sleep(for: .milliseconds(50))
            flight?.end()
            if end == .miniPlayer, !completed { context?.view(forKey: .to)?.removeFromSuperview() }
            context?.completeTransition(completed)
            onEnd()
        }
    }
}

extension PlayerTransition: UIViewControllerAnimatedTransitioning, UIViewControllerInteractiveTransitioning {
    func transitionDuration(using context: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        Self.duration
    }

    func animateTransition(using context: any UIViewControllerContextTransitioning) {
        guard let animator = prepare(context) else { return }
        animator.startAnimation()
        guard end == .player else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            morph.showControls()
        }
    }

    func startInteractiveTransition(_ context: any UIViewControllerContextTransitioning) {
        guard let animator = prepare(context) else { return }
        animator.pauseAnimation()
        pull(by: pulled)
        if let released { release(velocity: released) }
    }
}
