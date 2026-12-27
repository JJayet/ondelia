import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

extension CAFrameRateRange {
    /// What moves: 120 images a second where the screen can.
    static let full = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
}

/// Has the screen drawn at its full rate while something may be moving: from a touch until its animations are
/// over, and for those that start by themselves. Left alone, iOS settles for 60 or 80 images a second for most
/// animations. Never longer: it costs battery. In the first window only: an iPhone has one.
@MainActor
final class FrameRate {
    static let shared = FrameRate()
    private var link: UIUpdateLink?
    private var end = 0.0
    private var watch: Task<Void, Never>?

    func raise(for seconds: Double = 1.5) {
        end = max(end, CACurrentMediaTime() + seconds)
        guard watch == nil, let link else { return }
        link.isEnabled = true
        watch = Task {
            while case let left = end - CACurrentMediaTime(), left > 0 { try? await Task.sleep(for: .seconds(left)) }
            link.isEnabled = false
            watch = nil
        }
    }

    fileprivate func install(on window: UIWindow) {
        guard link == nil, !Platform.isMac, let scene = window.windowScene else { return }
        // It stops the app when it has nothing to do.
        let link = UIUpdateLink(windowScene: scene) { _, _ in }
        link.requiresContinuousUpdates = true
        link.preferredFrameRateRange = .full
        self.link = link
        window.addGestureRecognizer(MovingTouch(target: nil, action: nil))
        raise()
    }
}

extension View {
    /// On the window's content.
    func movesAtFullRate() -> some View { background { WindowFinder().accessibilityHidden(true) } }
}

private struct WindowFinder: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Finder() }
    func updateUIView(_ view: UIView, context: Context) {}

    private final class Finder: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            if let window { FrameRate.shared.install(on: window) }
        }
    }
}

/// Sees every touch in the window and takes none.
private final class MovingTouch: UIGestureRecognizer {
    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        (cancelsTouchesInView, delaysTouchesEnded) = (false, false)
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { FrameRate.shared.raise() }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { FrameRate.shared.raise() }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }

    private func finish(_ event: UIEvent) {
        FrameRate.shared.raise()
        if event.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true { state = .failed }
    }
}
