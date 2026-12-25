import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// The swipe that closes the player, from anywhere on it, buttons included.
///
/// The zoom that opened the player closes it with a swipe of its own, which follows the finger.
/// It is the system's to begin or not, and most of the player is controls; with Reduce Motion
/// there is no zoom, so no swipe either. This one asks for more travel than the system's: where
/// that one begins, the player is already moving and this one stays out of it.
struct SwipeDownGesture: UIGestureRecognizerRepresentable {
    var isEnabled = true
    let action: () -> Void

    func makeUIGestureRecognizer(context: Context) -> SwipeDownRecognizer { SwipeDownRecognizer() }

    func updateUIGestureRecognizer(_ recognizer: SwipeDownRecognizer, context: Context) {
        if recognizer.isEnabled != isEnabled { recognizer.isEnabled = isEnabled }
    }

    func handleUIGestureRecognizerAction(_ recognizer: SwipeDownRecognizer, context: Context) {
        if recognizer.state == .ended { action() }
    }
}

/// Recognized as soon as one finger has gone down far enough, without waiting for it to lift.
final class SwipeDownRecognizer: UIGestureRecognizer {
    enum Verdict { case waits, succeeds, fails }

    private var start: (location: CGPoint, time: TimeInterval)?

    /// What a finger that moved by `travel` since it landed, `elapsed` ago, is doing.
    nonisolated static func verdict(travel: CGSize, elapsed: TimeInterval) -> Verdict {
        // A finger that rests first is holding a button or a menu.
        guard elapsed <= 0.6 else { return .fails }
        guard hypot(travel.width, travel.height) >= 10 else { return .waits }
        guard travel.height > abs(travel.width) else { return .fails }
        return travel.height >= 40 ? .succeeds : .waits
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        // A second finger is a pinch, the system's to close the player with.
        guard start == nil, touches.count == 1, let touch = touches.first else {
            state = .failed
            return
        }
        // In the window: the player itself moves while it opens and closes.
        start = (touch.location(in: nil), touch.timestamp)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard state == .possible, let start, let touch = touches.first else { return }
        let location = touch.location(in: nil)
        let travel = CGSize(width: location.x - start.location.x, height: location.y - start.location.y)
        switch Self.verdict(travel: travel, elapsed: touch.timestamp - start.time) {
        case .waits: break
        case .succeeds: state = isInTransition ? .failed : .ended
        case .fails: state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        if state == .possible { state = .failed }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        if state == .possible { state = .failed }
    }

    override func reset() {
        super.reset()
        start = nil
    }

    /// A button under the finger is pressed from the start and would end this at once. A drag,
    /// the system's or the scrubber's, does end it.
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }

    /// The player is on its way in or out already, under the system's swipe perhaps.
    private var isInTransition: Bool {
        var responder = view?.next
        while let current = responder, !(current is UIViewController) { responder = current.next }
        return (responder as? UIViewController)?.transitionCoordinator != nil
    }
}
