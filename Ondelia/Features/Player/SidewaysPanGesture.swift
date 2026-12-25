import SwiftUI
import UIKit

/// A drag that sets off sideways. Any other fails at once and is left to whatever is around the
/// view: SwiftUI's `DragGesture` takes every direction, so the scrubber kept the swipes that
/// close the player, and moved the playback to where they started.
struct SidewaysPanGesture: UIGestureRecognizerRepresentable {
    /// Where the finger is across the view.
    let onChanged: (CGFloat) -> Void
    /// Where it lifted, nil when the system took the drag away.
    let onEnded: (CGFloat?) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) >= abs(velocity.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = context.converter.localLocation.x
        switch pan.state {
        case .began, .changed: onChanged(x)
        case .ended: onEnded(x)
        case .cancelled, .failed: onEnded(nil)
        default: break
        }
    }
}
