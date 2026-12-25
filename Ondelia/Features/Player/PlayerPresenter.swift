import SwiftUI
import UIKit

/// Covers the screen with the player, whose cover flies out of the mini player's and back.
///
/// SwiftUI's `fullScreenCover` has the same zoom, but only scales the whole player into the mini
/// one. UIKit's can also lay the large cover over the small one, and says where a swipe may
/// close the player; both take a presentation of UIKit's own.
struct PlayerPresenter<Content: View>: UIViewControllerRepresentable {
    let presented: UUID?
    let morph: PlayerMorph
    /// Off for Reduce Motion: the player slides up like any other cover.
    let zooms: Bool
    /// The player went under a swipe, without having been asked to.
    let onDismiss: () -> Void
    @ViewBuilder let content: (UUID) -> Content

    func makeUIViewController(context: Context) -> PlayerPresenterController {
        PlayerPresenterController(morph: morph)
    }

    func updateUIViewController(_ controller: PlayerPresenterController, context: Context) {
        controller.zooms = zooms
        controller.onDismiss = onDismiss
        // The presented screen is not under the tabs, so what they set does not reach it.
        let typeSize = context.environment.dynamicTypeSize
        controller.show(presented) { AnyView(content($0).id($0).dynamicTypeSize(typeSize)) }
    }
}

/// Brings the screen in line with what is asked, one transition at a time.
final class PlayerPresenterController: UIViewController {
    var zooms = true
    var onDismiss: () -> Void = {}

    private let morph: PlayerMorph
    private var wanted: UUID?
    private var content: (UUID) -> AnyView = { _ in AnyView(EmptyView()) }
    private(set) var player: PlayerHostingController?
    /// The player was told to go, as opposed to swiped away.
    private var isClosing = false
    private var retry: Task<Void, Never>?

    init(morph: PlayerMorph) {
        self.morph = morph
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.isUserInteractionEnabled = false
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        settle()
    }

    func show(_ id: UUID?, content: @escaping (UUID) -> AnyView) {
        wanted = id
        self.content = content
        if let id, let player, !isClosing { player.rootView = content(id) }
        // Called while SwiftUI updates its views, and presenting lays out more of them.
        Task { settle() }
    }

    private func settle() {
        if let player {
            // On its way in or out: it says when it has arrived.
            guard wanted == nil, !isClosing, !player.isBeingPresented, !player.isBeingDismissed else { return }
            isClosing = true
            player.presentingViewController?.dismiss(animated: true)
        } else if let wanted {
            present(wanted)
        }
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
        if zooms { player.preferredTransition = zoom }
        player.onAppear = { [weak self] in self?.settle() }
        player.onDismiss = { [weak self] in self?.playerIsGone() }
        self.player = player
        root.present(player, animated: true)
    }

    private func playerIsGone() {
        player = nil
        if !isClosing {
            wanted = nil
            onDismiss()
        }
        isClosing = false
        // Asked for again while it was closing.
        settle()
    }

    private var zoom: UIViewController.Transition {
        let options = UIViewController.Transition.ZoomOptions()
        options.alignmentRectProvider = { [morph] in morph.playerCoverFrame(in: $0.zoomedViewController) }
        // The player does not scroll: a swipe down closes it wherever it sets off.
        options.interactiveDismissShouldBegin = { $0.willBegin || $0.velocity.dy > abs($0.velocity.dx) }
        return .zoom(options: options) { [morph] _ in morph.miniCover }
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
