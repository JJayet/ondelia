import Observation
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Covers the screen with the player, which grows out of the mini player and shrinks back into
/// it (`PlayerFlight`). SwiftUI's `fullScreenCover` takes no transition of one's own.
struct PlayerPresenter<Content: View>: UIViewControllerRepresentable {
    let router: PlayerRouter
    /// Off for Reduce Motion: the player slides up like any other cover.
    let morphs: Bool
    /// The presented screen is not under the tabs: what they set for theirs has to be set again.
    @ViewBuilder let content: (UUID) -> Content

    func makeUIViewController(context: Context) -> PlayerPresenterController {
        PlayerPresenterController(router: router)
    }

    func updateUIViewController(_ controller: PlayerPresenterController, context: Context) {
        controller.morphs = morphs
        controller.content = { AnyView(content($0).modifier(FollowsScenePhase()).id($0)) }
    }
}

/// Tells the player whether it is on screen: SwiftUI does not, in a controller UIKit presents.
private struct FollowsScenePhase: ViewModifier {
    @State private var phase: ScenePhase = UIApplication.shared.applicationState == .background ? .background : .active

    func body(content: Content) -> some View {
        content
            .environment(\.scenePhase, phase)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                phase = .active
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                phase = .inactive
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                phase = .background
            }
    }
}

/// Brings the screen in line with the router, one transition at a time.
///
/// It watches the router itself: the player takes the tabs out of the window, and SwiftUI no
/// longer updates them there, so the presenter would never hear that the player is to close.
final class PlayerPresenterController: UIViewController {
    var morphs = true
    var content: (UUID) -> AnyView = { _ in AnyView(EmptyView()) }

    let router: PlayerRouter
    private var player: PlayerHostingController?
    private var playing: UUID?
    /// The player was told to go, as opposed to pulled down.
    private var isClosing = false
    /// The player is under a finger, or on its way since the finger let go.
    private var pull: PlayerTransition?
    private var watch: Task<Void, Never>?
    private var retry: Task<Void, Never>?

    init(router: PlayerRouter) {
        self.router = router
        super.init(nibName: nil, bundle: nil)
        watch = Task { [weak self] in
            for await _ in Observations({ (router.presented?.id, ThemeManager.shared.currentTheme) }) {
                guard let self else { return }
                settle()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

    deinit { watch?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.isUserInteractionEnabled = false
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        settle()
    }

    private func settle() {
        wearTheme()
        guard let player else {
            if let id = router.presented?.id { present(id) }
            return
        }
        // On its way in or out: it says when it has arrived.
        guard !isClosing, pull == nil, !player.isBeingPresented, !player.isBeingDismissed else { return }
        guard let id = router.presented?.id else {
            isClosing = true
            player.presentingViewController?.dismiss(animated: true)
            return
        }
        if id != playing {
            playing = id
            player.rootView = content(id)
        }
    }

    /// On the window: the appearance SwiftUI is told to prefer stops at the tabs, and the player and its sheets
    /// kept the device's.
    private func wearTheme() {
        let window = player?.viewIfLoaded?.window ?? viewIfLoaded?.window
        window?.overrideUserInterfaceStyle = UIUserInterfaceStyle(ThemeManager.shared.currentTheme.colorScheme)
    }

    private func present(_ id: UUID) {
        guard let root = viewIfLoaded?.window?.rootViewController else { return }
        // A menu or a sheet still closing: UIKit would drop the player. It waits its turn.
        guard root.presentedViewController == nil else {
            retry?.cancel()
            retry = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                if !Task.isCancelled { self?.settle() }
            }
            return
        }
        let player = PlayerHostingController(rootView: content(id))
        player.modalPresentationStyle = .fullScreen
        player.view.backgroundColor = .black
        if morphs {
            player.transitioningDelegate = self
            let recognizer = PullRecognizer(target: self, action: #selector(pulled))
            recognizer.delegate = self
            player.view.addGestureRecognizer(recognizer)
        }
        player.onAppear = { [weak self] in self?.settle() }
        player.onDismiss = { [weak self] in self?.playerIsGone() }
        player.onEscape = { [weak self] in self?.router.presented = nil }
        self.player = player
        playing = id
        root.present(player, animated: true)
    }

    private func playerIsGone() {
        player = nil
        playing = nil
        pull = nil
        if !isClosing { router.presented = nil }
        isClosing = false
        // Asked for again while it was closing.
        settle()
    }

    // MARK: Pulling the player down

    @objc private func pulled(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began: startPull()
        case .changed: pull?.pull(by: recognizer.translation(in: nil).y)
        case .ended: pull?.release(velocity: recognizer.velocity(in: nil).y)
        case .cancelled, .failed: pull?.release(velocity: -.infinity)
        default: break
        }
    }

    @discardableResult
    func startPull() -> PlayerTransition? {
        guard let player, pull == nil, !isClosing,
              !player.isBeingPresented, !player.isBeingDismissed else { return nil }
        let transition = PlayerTransition(to: .miniPlayer, with: router.morph) { [weak self] in
            self?.pull = nil
            self?.settle()
        }
        pull = transition
        player.presentingViewController?.dismiss(animated: true)
        return transition
    }
}

extension PlayerPresenterController: UIViewControllerTransitioningDelegate {
    func animationController(
        forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController
    ) -> (any UIViewControllerAnimatedTransitioning)? {
        PlayerTransition(to: .player, with: router.morph)
    }

    func animationController(forDismissed dismissed: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        pull ?? PlayerTransition(to: .miniPlayer, with: router.morph)
    }

    func interactionControllerForDismissal(
        using animator: any UIViewControllerAnimatedTransitioning
    ) -> (any UIViewControllerInteractiveTransitioning)? {
        pull
    }
}

extension PlayerPresenterController: UIGestureRecognizerDelegate {
    /// Any drag that sets off downwards is this one, but over the lists beside the wide player, which
    /// scroll.
    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let velocity = (recognizer as? UIPanGestureRecognizer)?.velocity(in: nil) else { return true }
        guard velocity.y > abs(velocity.x) else { return false }
        guard let player = recognizer.view,
              let touched = player.hitTest(recognizer.location(in: player), with: nil) else { return true }
        return !sequence(first: touched, next: \.superview).contains { $0 is UIScrollView }
    }
}

private final class PullRecognizer: UIPanGestureRecognizer {
    /// A button under the finger is pressed from the start and would end this at once. The
    /// scrubber's drag does end it.
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
}

final class PlayerHostingController: UIHostingController<AnyView> {
    var onAppear: () -> Void = {}
    var onDismiss: () -> Void = {}
    var onEscape: () -> Void = {}

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onAppear()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil { onDismiss() }
    }

    /// VoiceOver's two-finger scrub, which closes any other cover.
    override func accessibilityPerformEscape() -> Bool {
        onEscape()
        return true
    }
}
