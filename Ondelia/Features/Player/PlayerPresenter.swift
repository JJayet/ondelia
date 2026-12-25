import Observation
import SwiftUI
import UIKit

/// Covers the screen with the player, whose cover flies out of the mini player's and back.
///
/// SwiftUI's `fullScreenCover` has the same zoom, but only scales the whole player into the mini
/// one. UIKit's can also lay the large cover over the small one, and says where a swipe may
/// close the player; both take a presentation of UIKit's own.
struct PlayerPresenter<Content: View>: UIViewControllerRepresentable {
    let router: PlayerRouter
    /// Off for Reduce Motion: the player slides up like any other cover.
    let zooms: Bool
    /// The presented screen is not under the tabs: what they set for theirs has to be set again.
    @ViewBuilder let content: (UUID) -> Content

    func makeUIViewController(context: Context) -> PlayerPresenterController {
        PlayerPresenterController(router: router)
    }

    func updateUIViewController(_ controller: PlayerPresenterController, context: Context) {
        controller.zooms = zooms
        controller.content = { AnyView(content($0).id($0)) }
    }
}

/// Brings the screen in line with the router, one transition at a time.
///
/// It watches the router itself: the player takes the tabs out of the window, and SwiftUI no
/// longer updates them there, so the presenter would never hear that the player is to close.
final class PlayerPresenterController: UIViewController {
    var zooms = true
    var content: (UUID) -> AnyView = { _ in AnyView(EmptyView()) }

    private let router: PlayerRouter
    private var player: PlayerHostingController?
    private var playing: UUID?
    /// The player was told to go, as opposed to swiped away.
    private var isClosing = false
    private var watch: Task<Void, Never>?
    private var retry: Task<Void, Never>?

    init(router: PlayerRouter) {
        self.router = router
        super.init(nibName: nil, bundle: nil)
        watch = Task { [weak self] in
            for await _ in Observations({ router.presented?.id }) {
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
        guard let player else {
            if let id = router.presented?.id { present(id) }
            return
        }
        // On its way in or out: it says when it has arrived.
        guard !isClosing, !player.isBeingPresented, !player.isBeingDismissed else { return }
        // Unfolded, the player is a pane. The tabs see to that once they are back.
        guard let id = router.presented?.id, player.traitCollection.horizontalSizeClass != .regular else {
            isClosing = true
            player.presentingViewController?.dismiss(animated: true)
            return
        }
        if id != playing {
            playing = id
            player.rootView = content(id)
        }
    }

    private func present(_ id: UUID) {
        guard let root = viewIfLoaded?.window?.rootViewController,
              root.traitCollection.horizontalSizeClass != .regular else { return }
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
        if zooms { player.preferredTransition = zoom }
        player.onAppear = { [weak self] in self?.settle() }
        player.onDismiss = { [weak self] in self?.playerIsGone() }
        player.registerForTraitChanges([UITraitHorizontalSizeClass.self]) {
            [weak self] (_: PlayerHostingController, _: UITraitCollection) in
            self?.settle()
        }
        self.player = player
        playing = id
        root.present(player, animated: true)
    }

    private func playerIsGone() {
        player = nil
        playing = nil
        if !isClosing { router.presented = nil }
        isClosing = false
        // Asked for again while it was closing.
        settle()
    }

    private var zoom: UIViewController.Transition {
        let morph = router.morph
        let options = UIViewController.Transition.ZoomOptions()
        options.alignmentRectProvider = {
            let rect = morph.playerCoverFrame(in: $0.zoomedViewController)
            print("MORPHINFO|rect \(String(describing: rect)) source \(type(of: $0.sourceView)) \($0.sourceView.frame)")
            return rect
        }
        // The player does not scroll: a swipe down closes it wherever it sets off.
        options.interactiveDismissShouldBegin = { $0.willBegin || $0.velocity.dy > abs($0.velocity.dx) }
        return .zoom(options: options) { _ in
            let cover = morph.miniCover
            print("MORPHINFO|source in window \(cover?.window != nil)")
            return cover
        }
    }
}

final class PlayerHostingController: UIHostingController<AnyView> {
    var onAppear: () -> Void = {}
    var onDismiss: () -> Void = {}

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onAppear()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil { onDismiss() }
    }
}
